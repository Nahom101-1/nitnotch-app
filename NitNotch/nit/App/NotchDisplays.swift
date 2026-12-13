//
//  NotchDisplays.swift
//  NitNotch
//
//  The notch windows: one on the chosen display (the preferred one, or whichever is
//  active), or one on every display. Each window has its own view model, so every notch
//  opens and closes on its own. Windows follow display changes without being rebuilt, so
//  an open notch and its tab survive a monitor being plugged in.
//

import AppKit
import Defaults
import SwiftUI

@MainActor
final class NotchDisplays {
    struct Notch {
        let window: NotchWindow
        let model: NotchViewModel
    }

    /// By display UUID. In single-display mode there's at most one, under `single`.
    private(set) var notches: [String: Notch] = [:]
    /// The single-display notch keeps one view model for its whole life.
    let singleModel = NotchViewModel()
    private static let single = "single"

    private var lockScreen = false
    private let coordinator = NotchCoordinator.shared
    private var lastScreens: [String] = []

    var all: [Notch] { Array(notches.values) }

    // MARK: - Placing

    /// Creates, moves and removes windows to match the displays and settings.
    func refresh(fadeIn: Bool = false) {
        if Defaults[.showOnAllDisplays] {
            let screens = Dictionary(NSScreen.screens.compactMap { s in s.displayUUID.map { ($0, s) } }, uniquingKeysWith: { a, _ in a })
            for (uuid, notch) in notches where screens[uuid] == nil { close(notch); notches[uuid] = nil }
            for (uuid, screen) in screens {
                let notch = notches[uuid] ?? make(on: screen, model: NotchViewModel(screenUUID: uuid))
                notches[uuid] = notch
                place(notch, on: screen, fadeIn: fadeIn)
            }
        } else {
            guard let screen = chosenScreen(), let uuid = screen.displayUUID else {
                // The preferred display is gone and following the active one is off
                notches[Self.single]?.window.alphaValue = 0
                return
            }
            coordinator.selectedScreenUUID = uuid
            singleModel.screenUUID = uuid
            let notch = notches[Self.single] ?? make(on: screen, model: singleModel)
            notches[Self.single] = notch
            place(notch, on: screen, fadeIn: fadeIn)
        }
    }

    /// After switching between one display and all displays: start over.
    func rebuild() {
        notches.values.forEach(close)
        notches = [:]
        refresh(fadeIn: true)
    }

    /// Displays plugged in, removed, rearranged or rescaled since last time.
    func screensChanged() -> Bool {
        let now = NSScreen.screens.map { "\($0.displayUUID ?? "?")@\($0.frame)@\($0.backingScaleFactor)" }.sorted()
        defer { lastScreens = now }
        return now != lastScreens
    }

    private func chosenScreen() -> NSScreen? {
        if let preferred = coordinator.preferredScreenUUID, let screen = NSScreen.screen(withUUID: preferred) { return screen }
        return Defaults[.automaticallySwitchDisplay] ? NSScreen.main : nil
    }

    private func make(on screen: NSScreen, model: NotchViewModel) -> Notch {
        let window = NotchWindow(contentRect: NSRect(origin: .zero, size: windowSize),
                                 styleMask: [.borderless, .nonactivatingPanel, .utilityWindow, .hudWindow],
                                 backing: .buffered, defer: false)
        if lockScreen { window.enableSkyLight() }
        // The window covers the menu bar and camera housing, where macOS reports a top safe
        // area; honouring it would push the open notch down and show the menu bar above it
        let host = NSHostingView(rootView: ContentView()
            .environmentObject(model)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea())
        host.safeAreaRegions = []
        window.contentView = host
        window.orderFrontRegardless()
        NotchSpaceManager.shared.notchSpace.windows.insert(window)
        AuraWindow.attach(to: window, viewModel: model)
        return Notch(window: window, model: model)
    }

    /// Top centre of the screen; the closed notch takes this display's size and shape.
    private func place(_ notch: Notch, on screen: NSScreen, fadeIn: Bool) {
        if fadeIn { notch.window.alphaValue = 0 }
        let frame = screen.frame
        notch.window.setFrameOrigin(NSPoint(x: frame.midX - notch.window.frame.width / 2,
                                            y: frame.maxY - notch.window.frame.height))
        notch.window.alphaValue = 1
        if notch.model.notchState == .closed { notch.model.close() }
    }

    private func close(_ notch: Notch) {
        notch.window.close()
        NotchSpaceManager.shared.notchSpace.windows.remove(notch.window)
    }

    func closeAll() {
        notches.values.forEach(close)
        notches = [:]
    }

    // MARK: - Finding

    /// The notch on the display under `point` (the pointer), or the single one.
    func notch(under point: NSPoint) -> Notch? {
        if Defaults[.showOnAllDisplays],
           let uuid = NSScreen.screens.first(where: { $0.frame.contains(point) })?.displayUUID {
            return notches[uuid]
        }
        return notches[Self.single] ?? notches.values.first
    }

    /// The notch on this display, if it has one.
    func notch(on screen: NSScreen) -> Notch? {
        if Defaults[.showOnAllDisplays] { return screen.displayUUID.flatMap { notches[$0] } }
        guard let single = notches[Self.single], single.window.screen == screen else { return nil }
        return single
    }

    /// The displays that have a notch now.
    var screens: [NSScreen] {
        notches.values.compactMap { $0.window.screen }
    }

    // MARK: - Lock screen

    /// While locked, the notch shows on the lock screen (or not at all, per settings).
    func setLocked(_ locked: Bool) {
        lockScreen = locked
        if Defaults[.showOnLockScreen] {
            if locked {
                notches.values.forEach { $0.window.enableSkyLight() }
            } else {
                // A beat later, or the notch flickers as the lock screen goes
                Task {
                    try? await Task.sleep(for: .milliseconds(150))
                    self.notches.values.forEach { $0.window.disableSkyLight() }
                }
            }
        } else {
            locked ? closeAll() : refresh(fadeIn: true)
        }
    }
}
