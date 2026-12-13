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

/// The timer in the open notch's header: a ring while running, a popover to start or stop.
struct FocusTimerButton: View {
    @EnvironmentObject var vm: NotchViewModel
    @ObservedObject private var focus = FocusTimerManager.shared
    @ObservedObject private var music = MusicManager.shared
    @Default(.focusTimerMinutes) private var defaultMinutes
    @State private var showMenu = false

    var body: some View {
        let ink = music.ink
        Button { showMenu.toggle() } label: {
            HStack(spacing: 4) {
                if focus.isActive {
                    TimelineView(.periodic(from: .now, by: 1)) { timeline in
                        HStack(spacing: 4) {
                            ZStack {
                                Circle().stroke(ink.secondaryText.opacity(0.3), lineWidth: 2)
                                Circle()
                                    .trim(from: 0, to: focus.progressRemaining(at: timeline.date))
                                    .stroke(NitTheme.orchid, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                            }
                            .frame(width: 13, height: 13)
                            Text(Self.short(focus.remaining(at: timeline.date)))
                                .font(NitTheme.mono(NitTheme.Size.data))
                                .monospacedDigit()
                                .foregroundStyle(ink.secondaryText)
                                .fixedSize()
                        }
                    }
                } else {
                    Image(systemName: "timer")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(ink.secondaryText)
                }
            }
            .padding(.horizontal, NitTheme.Space.xs)
            .frame(height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle())
        .help("Focus timer")
        .accessibilityLabel(focus.isActive ? "Focus timer, \(Self.clock(focus.remaining())) left" : "Focus timer")
        .popover(isPresented: $showMenu, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: NitTheme.Space.s) {
                Text("Focus").font(NitTheme.titleSerif(NitTheme.Size.heading))
                if focus.isActive {
                    HStack {
                        Button(focus.isPaused ? "Resume" : "Pause") { focus.togglePause() }
                        Button("Stop", role: .destructive) {
                            focus.stop()
                            showMenu = false
                        }
                    }
                } else {
                    HStack {
                        ForEach(Array(Set([15, 25, 50, defaultMinutes])).sorted(), id: \.self) { minutes in
                            Button("\(minutes) min") {
                                focus.start(minutes: minutes)
                                showMenu = false
                            }
                        }
                    }
                    Text("A ring counts down beside the notch. ⌘⇧⌥F starts or pauses it from anywhere.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(NitTheme.Space.l)
            .frame(width: 260)
        }
        // Keeps the notch open while the popover is up, like the battery's
        .onChange(of: showMenu) { vm.isBatteryPopoverActive = showMenu }
    }

    /// "12m", or seconds in the last minute: short enough for the header.
    nonisolated static func short(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        return total < 60 ? "\(total)s" : "\((total + 59) / 60)m"
    }

    /// "24:59", "1:05:00".
    nonisolated static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}
