//
//  EscapeToClose.swift
//  NitNotch
//
//  Escape closes the open notch. The notch never takes keyboard focus, so this listens to
//  key presses only while it's open (global monitors need Accessibility, which the volume
//  HUD already asks for; without it, Escape just does nothing).
//

import AppKit

@MainActor
final class EscapeToClose {
    static let shared = EscapeToClose()

    private var monitors: [Any] = []
    /// One close action per open notch (one per display); Escape closes them all.
    private var actions: [ObjectIdentifier: () -> Void] = [:]

    func set(active: Bool, for owner: AnyObject, action: @escaping () -> Void) {
        let id = ObjectIdentifier(owner)
        if active {
            actions[id] = action
            install()
        } else {
            actions[id] = nil
            if actions.isEmpty { remove() }
        }
    }

    private func install() {
        guard monitors.isEmpty else { return }
        let handler: (NSEvent) -> Void = { [weak self] event in
            guard event.keyCode == 53 else { return } // Escape
            Task { @MainActor in self?.actions.values.forEach { $0() } }
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: handler) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { event in
            handler(event)
            return event
        }) {
            monitors.append(local)
        }
    }

    private func remove() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
    }
}
