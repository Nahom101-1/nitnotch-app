//
//  FocusTimerControls.swift
//  NitNotch
//
//  Menu bar items and the keyboard shortcut for the focus timer.
//

import Defaults
import KeyboardShortcuts
import SwiftUI

extension KeyboardShortcuts.Name {
    /// Starts a focus timer, or pauses / resumes the running one.
    static let toggleFocusTimer = Self("toggleFocusTimer", default: .init(.f, modifiers: [.command, .shift, .option]))
}

extension FocusTimerManager {
    func installShortcut() {
        KeyboardShortcuts.onKeyDown(for: .toggleFocusTimer) {
            Task { @MainActor in
                let focus = FocusTimerManager.shared
                focus.isActive ? focus.togglePause() : focus.start()
            }
        }
    }
}

struct FocusTimerMenu: View {
    @ObservedObject var focus = FocusTimerManager.shared
    @Default(.focusTimerMinutes) private var defaultMinutes

    var body: some View {
        Menu("Focus Timer") {
            if focus.isActive {
                Button(focus.isPaused ? "Resume" : "Pause") { focus.togglePause() }
                Button("Stop") { focus.stop() }
            } else {
                Button("Start \(defaultMinutes) min") { focus.start(minutes: defaultMinutes) }
                ForEach([15, 25, 50].filter { $0 != defaultMinutes }, id: \.self) { minutes in
                    Button("Start \(minutes) min") { focus.start(minutes: minutes) }
                }
            }
        }
    }
}
