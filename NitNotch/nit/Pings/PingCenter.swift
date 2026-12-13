//
//  PingCenter.swift
//  NitNotch
//
//  The notch's attention queue. "Done" pings from the terminal, agents and CI arrive
//  through nitnotch://ping?title=…&status=ok|fail|info&detail=…; NitNotch posts its own
//  too (a finished focus timer, a failed share). One at a time, rate-limited.
//
//  Outcomes (ok, fail) are worth a moment of attention: the notch grows a row to say what
//  happened. Notes (info) stay a quiet glyph, and so does everything during a call.
//

import AppKit
import Combine
import Defaults
import Foundation
import SwiftUI

struct Ping: Identifiable, Equatable {
    enum Status: String {
        case ok, fail, info

        var color: Color {
            switch self {
            case .ok: return NitTheme.mint
            case .fail: return NitTheme.coral
            case .info: return NitTheme.sky
            }
        }

        /// The short word in the glyph when the full message is in the attention row.
        var label: String {
            switch self {
            case .ok: return "Done"
            case .fail: return "Failed"
            case .info: return "Note"
            }
        }
    }

    let id = UUID()
    let title: String
    let detail: String?
    let status: Status
    let date: Date
    /// Shown with an attention row under the glyph, not just in it.
    var prominent = false
    /// Clicking the notch while this shows brings this app forward (a terminal, an editor).
    var activate: String?
    /// Opened on click instead, e.g. a CI run's web page.
    var link: URL?
    var duration: TimeInterval = 6
    /// Pings with a tag replace each other and can be dismissed when they no longer apply.
    var tag: String?
    /// The short word in the glyph, when the status word doesn't fit ("You're up").
    var badge: String?

    var isActionable: Bool { activate != nil || link != nil }

    /// Outcomes get attention; notes don't, and nothing does while the microphone is busy.
    static func isProminent(_ status: Status, inCall: Bool) -> Bool {
        status != .info && !inCall
    }
}

@MainActor
final class PingCenter: ObservableObject {
    static let shared = PingCenter()

    /// The ping currently shown in the notch.
    @Published private(set) var current: Ping?
    /// Most recent pings, newest first.
    @Published private(set) var recent: [Ping] = []

    private var queue: [Ping] = []
    private var displayTask: Task<Void, Never>?
    private var receivedDates: [Date] = []

    private let displayDuration: TimeInterval = 6
    private let maxTitleLength = 60
    private let maxDetailLength = 80
    /// Any process can open a nitnotch:// URL, so cap how fast pings can arrive.
    private let rateLimit = (count: 5, window: TimeInterval(10))

    private init() {}

    /// Handles nitnotch:// URLs. Returns false for URLs this center doesn't own.
    @discardableResult
    func handle(url: URL) -> Bool {
        guard url.scheme?.lowercased() == "nitnotch", url.host?.lowercased() == "ping" else { return false }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first { $0.name == name }?.value?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let title = value("title").flatMap { $0.isEmpty ? nil : $0 } ?? "Done"
        post(title: title, detail: value("detail"), status: Ping.Status(rawValue: value("status") ?? "") ?? .info)
        return true
    }

    func post(title: String, detail: String?, status: Ping.Status, prominent: Bool? = nil,
              activate: String? = nil, link: URL? = nil, duration: TimeInterval? = nil, tag: String? = nil,
              badge: String? = nil) {
        let now = Date()
        receivedDates = receivedDates.filter { now.timeIntervalSince($0) < rateLimit.window }
        guard receivedDates.count < rateLimit.count else { return }
        receivedDates.append(now)

        let inCall = Defaults[.quietDuringCalls] && CallDetector.isMicrophoneInUse
        let ping = Ping(
            title: String(title.prefix(maxTitleLength)),
            detail: detail.flatMap { $0.isEmpty ? nil : String($0.prefix(maxDetailLength)) },
            status: status,
            date: now,
            prominent: (prominent ?? Ping.isProminent(status, inCall: false)) && !inCall,
            activate: activate,
            link: link,
            duration: duration ?? displayDuration,
            tag: tag,
            badge: badge
        )
        if let tag {
            // A newer word on the same thing replaces the older one
            queue.removeAll { $0.tag == tag }
            if current?.tag == tag { showNow(ping); return }
        }
        recent.insert(ping, at: 0)
        recent = Array(recent.prefix(20))
        queue.append(ping)
        showNextIfIdle()
    }

    /// Clears a tagged ping (shown or queued) that no longer applies.
    func dismiss(tag: String) {
        queue.removeAll { $0.tag == tag }
        guard current?.tag == tag else { return }
        displayTask?.cancel()
        withAnimation(NitTheme.openSpring) { current = nil }
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            self?.showNextIfIdle()
        }
    }

    /// The click on an actionable ping: bring its app forward or open its link.
    func performAction() -> Bool {
        guard let ping = current, ping.isActionable else { return false }
        if let id = ping.activate, let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first {
            app.activate()
        } else if let link = ping.link {
            NSWorkspace.shared.open(link)
        }
        dismiss(tag: ping.tag ?? "")
        if ping.tag == nil { withAnimation(NitTheme.openSpring) { current = nil } }
        return true
    }

    private func showNow(_ ping: Ping) {
        displayTask?.cancel()
        current = nil
        queue.insert(ping, at: 0)
        showNextIfIdle()
    }

    private func showNextIfIdle() {
        guard current == nil, !queue.isEmpty else { return }
        let ping = queue.removeFirst()
        withAnimation(NitTheme.openSpring) { current = ping }
        displayTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(ping.duration))
            guard !Task.isCancelled, let self else { return }
            withAnimation(NitTheme.openSpring) { self.current = nil }
            // Brief gap so consecutive pings read as separate events
            try? await Task.sleep(for: .milliseconds(250))
            self.showNextIfIdle()
        }
    }
}
