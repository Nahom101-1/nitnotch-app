//
//  SettingsWindowController.swift
//  NitNotch
//
//  The settings window. NitNotch has no Dock icon; while settings are open it becomes a
//  regular app (Dock icon, ⌘-Tab) and goes back to the background when they close. The
//  pages are built on open and released on close, so closed settings cost no memory.
//

import AppKit
import SwiftUI

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 600),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: true)
        window.title = "NitNotch Settings"
        window.toolbarStyle = .unified
        window.collectionBehavior = [.managed, .participatesInCycle, .fullScreenAuxiliary]
        window.identifier = NSUserInterfaceItemIdentifier("NitNotchSettingsWindow")
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func showWindow(page: SettingsPageID) {
        SettingsNavigation.shared.page = page
        showWindow()
    }

    func showWindow() {
        guard let window else { return }
        NSApp.setActivationPolicy(.regular)
        if window.contentView == nil || !window.isVisible {
            window.contentView = NSHostingView(rootView: SettingsView())
            window.center()
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
    }

    func windowWillClose(_ notification: Notification) {
        // A page waiting for Accessibility stops checking with the window gone
        XPCHelperClient.shared.stopMonitoringAccessibilityAuthorization()
        NSApp.setActivationPolicy(.accessory)
        // Release the pages once the close animation is over
        DispatchQueue.main.async { [weak self] in
            guard let window = self?.window, !window.isVisible else { return }
            window.contentView = nil
            NitRuntime.shared.trimMemorySoon()
        }
    }
}
