//
//  UnreadWatcher.swift
//  NitNotch
//
//  New messages, without macOS's notification banners: the red badges on Dock icons are
//  read through the helper (Accessibility), and when a chosen app's count goes up while
//  you're elsewhere, the notch says so and clicking it opens that app. Off by default.
//

import AppKit
import Combine
import Defaults

extension Defaults.Keys {
    static let unreadAlerts = Key<Bool>("unreadAlerts", default: false)
    /// Apps whose new messages are worth a word in the notch, by bundle ID.
    static let unreadApps = Key<[String]>("unreadApps", default: [
        "com.apple.MobileSMS", "com.apple.mail", "net.whatsapp.WhatsApp", "com.tinyspeck.slackmacgap",
        "ru.keepcoder.Telegram", "org.whispersystems.signal-desktop", "com.hnc.Discord", "com.microsoft.teams2",
    ])
}

@MainActor
final class UnreadWatcher: ObservableObject {
    static let shared = UnreadWatcher()

    /// The latest badges, for Settings to list apps that have some.
    @Published private(set) var badges: [String: String] = [:]

    private var known: [String: Int]?
    private var task: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    private init() {}

    func start() {
        Defaults.publisher(.unreadAlerts).map(\.newValue)
            .sink { [weak self] on in self?.setRunning(on) }
            .store(in: &cancellables)
    }

    private func setRunning(_ on: Bool) {
        task?.cancel()
        known = nil
        guard on else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                if !NitRuntime.shared.isDisplayAsleep { await self?.poll() }
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    private func poll() async {
        let current = await XPCHelperClient.shared.dockBadges()
        badges = current
        let counts = current.mapValues(Self.count)
        defer { known = counts }
        // The first look is the baseline: what was already unread isn't news
        guard let known else { return }
        let frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        for (bundleID, added) in Self.newMessages(previous: known, current: counts, watched: Set(Defaults[.unreadApps]))
            where bundleID != frontmost {
            announce(bundleID, added: added, total: counts[bundleID] ?? added)
        }
    }

    /// A badge's number; a dot or other mark counts as one.
    nonisolated static func count(_ label: String) -> Int {
        Int(label.filter(\.isNumber)) ?? 1
    }

    /// Watched apps whose count went up, with how many arrived.
    nonisolated static func newMessages(previous: [String: Int], current: [String: Int], watched: Set<String>) -> [(String, Int)] {
        current.compactMap { bundleID, count in
            let before = previous[bundleID] ?? 0
            return watched.contains(bundleID) && count > before ? (bundleID, count - before) : nil
        }
        .sorted { $0.0 < $1.0 }
    }

    private func announce(_ bundleID: String, added: Int, total: Int) {
        let name = Self.appName(bundleID)
        PingCenter.shared.post(title: name, detail: added == 1 ? "New message" : "\(added) new messages",
                               status: .info, prominent: true, activate: bundleID, duration: 6,
                               tag: "unread-\(bundleID)", badge: "\(total)")
        Metrics.shared.count(.unreadAlerts)
    }

    static func appName(_ bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}
