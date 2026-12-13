//
//  ApplicationRelauncher.swift
//  NitNotch
//

import AppKit

/// "Restart NitNotch" in the menu: a fresh copy starts, then this one quits.
enum ApplicationRelauncher {
    static func restart() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}
