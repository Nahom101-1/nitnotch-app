//
//  NitNotchApp.swift
//  NitNotch
//
//  The app: a menu bar item, and the notch itself (NotchDisplays). Launch starts the
//  services in order, routes settings changes, the lock screen, wake and the keyboard
//  shortcuts to the notches, and handles nitnotch:// links from scripts and hooks.
//

import AppKit
import Defaults
import KeyboardShortcuts
import SwiftUI

@main
struct NitNotchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Default(.menubarIcon) private var showMenuBarIcon

    var body: some Scene {
        MenuBarExtra("NitNotch", image: "MenuBarIcon", isInserted: $showMenuBarIcon) {
            LicenceMenuItem()
            Button("Settings") {
                DispatchQueue.main.async { SettingsWindowController.shared.showWindow() }
            }
            .keyboardShortcut(KeyEquivalent(","), modifiers: .command)
            FocusTimerMenu()
            Divider()
            Button("Send Feedback…") { FeedbackWindowController.shared.show() }
            CheckForUpdatesItem()
            Button("Restart NitNotch") { ApplicationRelauncher.restart() }
            Button("Quit", role: .destructive) { NSApplication.shared.terminate(nil) }
                .keyboardShortcut(KeyEquivalent("Q"), modifiers: .command)
        }
    }
}

extension Notification.Name {
    static let selectedScreenChanged = Notification.Name("SelectedScreenChanged")
    static let notchHeightChanged = Notification.Name("NotchHeightChanged")
    static let showOnAllDisplaysChanged = Notification.Name("showOnAllDisplaysChanged")
    static let automaticallySwitchDisplayChanged = Notification.Name("automaticallySwitchDisplayChanged")
    static let expandedDragDetectionChanged = Notification.Name("expandedDragDetectionChanged")
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let displays = NotchDisplays()
    private lazy var dragWatch = NotchDragWatch(displays: displays)
    private var onboarding: NSWindowController?
    /// The shortcut opened the notch; it closes itself unless the pointer arrives.
    private var shortcutClose: Task<Void, Never>?
    private var tokens: [(NotificationCenter, NSObjectProtocol)] = []

    /// The notch view model for one-display mode (kept for code that predates all-displays).
    var vm: NotchViewModel { displays.singleModel }

    private var isTesting: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillFinishLaunching(_ notification: Notification) {
        guard !isTesting else { return }
        Migrations.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Unit tests run inside the app; they need its code, not its windows
        guard !isTesting else { return }
        NitTheme.registerFonts()
        startServices()
        displays.refresh(fadeIn: true)
        _ = displays.screensChanged()
        dragWatch.refresh()
        observe()
        installShortcuts()
        // After the notch is up: the first start waits for the Bluetooth permission prompt
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            MainActor.assumeIsolated { BluetoothAudioManager.shared.follow() }
        }
        if NotchCoordinator.shared.firstLaunch {
            DispatchQueue.main.async { self.showOnboarding() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // The Tray saves in the background; finish before the app goes
        ShelfPersistenceService.shared.flush()
        for (center, token) in tokens { center.removeObserver(token) }
        MusicManager.shared.destroy()
        dragWatch.stop()
        displays.closeAll()
        XPCHelperClient.shared.stopMonitoringAccessibilityAuthorization()
    }

    /// nitnotch:// links from the `nitnotch` CLI, agent hooks and scripts; Spotify's sign-in.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if SpotifyAuth.shared.handle(url: url) || openOrClose(url) || AgentCenter.handle(url) { continue }
            PingCenter.shared.handle(url: url)
        }
    }

    // MARK: - Launch

    private func startServices() {
        FocusTimerManager.shared.installShortcut()
        TrackChangeFlash.shared.start()
        SpotifyStore.shared.start()
        ClosedLyricsModel.shared.start()
        Metrics.shared.start()
        LicenceStore.shared.start()
        ClipboardWatcher.shared.start()
        FolderWatcher.screenshots.start()
        FolderWatcher.downloads.start()
        GitHubActionsWatcher.shared.start()
        UpcomingEvents.shared.start()
        UnreadWatcher.shared.start()
        FestiveGreeter.shared.start()
        ShelfStateViewModel.shared.startExpiry()
        _ = Updates.shared
    }

    private func observe() {
        let center = NotificationCenter.default
        func on(_ name: Notification.Name, _ center: NotificationCenter = center, _ act: @escaping @Sendable @MainActor () -> Void) {
            tokens.append((center, center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated(act)
            }))
        }
        // Displays and settings
        on(NSApplication.didChangeScreenParametersNotification) { [unowned self] in
            // Only real changes: macOS posts this for many reasons
            guard displays.screensChanged() else { return }
            displays.refresh()
            dragWatch.refresh()
        }
        on(.selectedScreenChanged) { [unowned self] in displays.refresh(fadeIn: true); dragWatch.refresh() }
        on(.notchHeightChanged) { [unowned self] in displays.refresh(); dragWatch.refresh() }
        on(.showOnAllDisplaysChanged) { [unowned self] in displays.rebuild(); dragWatch.refresh() }
        on(.automaticallySwitchDisplayChanged) { [unowned self] in displays.refresh(fadeIn: true); dragWatch.refresh() }
        on(.expandedDragDetectionChanged) { [unowned self] in dragWatch.refresh() }

        // Sleep and wake
        let workspace = NSWorkspace.shared.notificationCenter
        on(NSWorkspace.screensDidSleepNotification, workspace) { NitRuntime.shared.isDisplayAsleep = true }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            on(name, workspace) { [unowned self] in
                // The music app may have moved on and displays may have changed
                NitRuntime.shared.isDisplayAsleep = false
                displays.refresh()
                dragWatch.refresh()
                MusicManager.shared.systemDidWake()
            }
        }

        // The lock screen
        let distributed = DistributedNotificationCenter.default()
        on(.init("com.apple.screenIsLocked"), distributed) { [unowned self] in displays.setLocked(true) }
        on(.init("com.apple.screenIsUnlocked"), distributed) { [unowned self] in displays.setLocked(false) }
    }

    private func installShortcuts() {
        KeyboardShortcuts.onKeyDown(for: .toggleSneakPeek) {
            Task { @MainActor in TrackChangeFlash.shared.replay() }
        }
        KeyboardShortcuts.onKeyDown(for: .toggleNotchOpen) { [weak self] in
            Task { @MainActor in self?.toggleFromKeyboard() }
        }
    }

    /// ⌘⇧I: opens or closes the notch on the display under the pointer. Opened this way, it
    /// closes itself after a moment unless the pointer has moved onto it.
    private func toggleFromKeyboard() {
        guard let notch = displays.notch(under: NSEvent.mouseLocation) else { return }
        shortcutClose?.cancel()
        guard notch.model.notchState == .closed else { return notch.model.close() }
        notch.model.open()
        shortcutClose = Task { [weak notch = notch.window, model = notch.model] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, notch?.frame.contains(NSEvent.mouseLocation) != true else { return }
            model.close()
        }
    }

    /// nitnotch://open and nitnotch://close, for Shortcuts and scripts.
    private func openOrClose(_ url: URL) -> Bool {
        guard url.scheme == "nitnotch", let host = url.host(), host == "open" || host == "close",
              let notch = displays.notch(under: NSEvent.mouseLocation) else { return false }
        withAnimation(NitTheme.openSpring) { host == "open" ? notch.model.open() : notch.model.close() }
        return true
    }

    // MARK: - Onboarding

    private func showOnboarding(step: OnboardingStep = .welcome) {
        if onboarding == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 600),
                                  styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isRestorable = false
            window.identifier = NSUserInterfaceItemIdentifier("OnboardingWindow")
            window.contentView = NSHostingView(rootView: OnboardingView(
                step: step,
                onFinish: {
                    window.close()
                    NSApp.deactivate()
                },
                onOpenSettings: {
                    window.close()
                    SettingsWindowController.shared.showWindow()
                }))
            window.center()
            onboarding = NSWindowController(window: window)
        }
        NSApp.activate(ignoringOtherApps: true)
        onboarding?.window?.makeKeyAndOrderFront(nil)
    }
}
