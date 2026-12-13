//
//  NotchCoordinator.swift
//  NitNotch
//
//  App-wide notch state: which tab is open, the display it lives on, and the two brief
//  moments that show while it's closed: the level peek (volume, brightness, keyboard
//  light, microphone) and the expanding battery flash.
//

import AppKit
import Combine
import Defaults
import SwiftUI

enum SneakContentType {
    case brightness, volume, backlight, music, mic, battery, download
}

/// A level briefly shown in the notch.
struct sneakPeek {
    var show = false
    var type: SneakContentType = .music
    var value: CGFloat = 0
    var icon = ""
}

/// The closed notch widening for a moment (plugging in the charger).
struct ExpandedItem {
    var show = false
    var type: SneakContentType = .battery
    var value: CGFloat = 0
}

@MainActor
final class NotchCoordinator: ObservableObject {
    static let shared = NotchCoordinator()

    @Published var currentView: NotchViews = .home {
        didSet { if currentView != oldValue { Metrics.shared.count(currentView.usageCounter) } }
    }
    /// The welcome animation on first launch.
    @Published var helloAnimationRunning = false

    @AppStorage("firstLaunch") var firstLaunch = true
    @AppStorage("musicLiveActivityEnabled") var musicLiveActivityEnabled = true

    @AppStorage("alwaysShowTabs") var alwaysShowTabs = true {
        didSet {
            guard !alwaysShowTabs else { return }
            openLastTabByDefault = false
            if ShelfStateViewModel.shared.isEmpty || !Defaults[.openShelfByDefault] { currentView = .home }
        }
    }

    @AppStorage("openLastTabByDefault") var openLastTabByDefault = false {
        didSet { if openLastTabByDefault { alwaysShowTabs = true } }
    }

    /// The display chosen in settings (when not following the active one or showing on all).
    @AppStorage("preferred_screen_uuid") var preferredScreenUUID: String? {
        didSet {
            if let preferredScreenUUID { selectedScreenUUID = preferredScreenUUID }
            NotificationCenter.default.post(name: .selectedScreenChanged, object: nil)
        }
    }

    /// The display the notch is on now.
    @Published var selectedScreenUUID = NSScreen.main?.displayUUID ?? ""

    @Published var sneakPeek: sneakPeek = .init() {
        didSet { sneakPeek.show ? hide(after: peekDuration) : peekTask?.cancel() }
    }

    @Published var expandingView = ExpandedItem() {
        didSet { expandingView.show ? collapse(after: expandingView.type == .download ? 2 : 3) : expandTask?.cancel() }
    }

    private var peekDuration: TimeInterval = 1.5
    private var peekTask: Task<Void, Never>?
    private var expandTask: Task<Void, Never>?

    private init() {
        migrateScreenName()
        selectedScreenUUID = preferredScreenUUID ?? NSScreen.main?.displayUUID ?? ""
        helloAnimationRunning = firstLaunch
        MediaKeyInterceptor.shared.followSettings()
    }

    /// Older versions saved the display by name; names aren't unique, UUIDs are.
    private func migrateScreenName() {
        let defaults = UserDefaults.standard
        guard preferredScreenUUID == nil else { return }
        if let name = defaults.string(forKey: "preferred_screen_name") {
            preferredScreenUUID = NSScreen.screens.first { $0.localizedName == name }?.displayUUID ?? NSScreen.main?.displayUUID
            defaults.removeObject(forKey: "preferred_screen_name")
        } else {
            preferredScreenUUID = NSScreen.main?.displayUUID
        }
    }

    // MARK: - Level peek

    /// Shows (or hides) a level in the notch. Levels other than music show only when NitNotch
    /// replaces the system's overlay.
    func toggleSneakPeek(status: Bool, type: SneakContentType, duration: TimeInterval = 1.5, value: CGFloat = 0,
                         icon: String = "") {
        guard type == .music || Defaults[.hudReplacement] else { return }
        peekDuration = duration
        withAnimation(NitMotion.morph) {
            sneakPeek = .init(show: status, type: type, value: value, icon: icon)
        }
    }

    private func hide(after seconds: TimeInterval) {
        peekTask?.cancel()
        peekTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, !Task.isCancelled else { return }
            withAnimation { self.toggleSneakPeek(status: false, type: .music) }
        }
    }

    // MARK: - Expanding flash

    func toggleExpandingView(status: Bool, type: SneakContentType, value: CGFloat = 0) {
        withAnimation(NitMotion.morph) {
            expandingView = .init(show: status, type: type, value: value)
        }
    }

    private func collapse(after seconds: TimeInterval) {
        expandTask?.cancel()
        let type = expandingView.type
        expandTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, !Task.isCancelled else { return }
            self.toggleExpandingView(status: false, type: type)
        }
    }
}
