//
//  GeneralSettings.swift
//  NitNotch
//

import Defaults
import KeyboardShortcuts
import LaunchAtLogin
import SwiftUI

struct GeneralSettings: View {
    @State private var screens: [(uuid: String, name: String)] = GeneralSettings.currentScreens()
    @ObservedObject var coordinator = NotchCoordinator.shared

    @Default(.gestureSensitivity) var gestureSensitivity
    @Default(.minimumHoverDuration) var minimumHoverDuration
    @Default(.showOnAllDisplays) var showOnAllDisplays
    @Default(.automaticallySwitchDisplay) var automaticallySwitchDisplay
    @Default(.enableGestures) var enableGestures
    @Default(.openNotchOnHover) var openNotchOnHover
    @Default(.peekOnHover) var peekOnHover

    var body: some View {
        SettingsPage(title: "General", symbol: "gearshape.fill",
                     subtitle: "How NitNotch starts and opens.", tint: .gray) {
            Section {
                LaunchAtLogin.Toggle("Launch at login")
                Toggle("Show menu bar icon", isOn: Binding(
                    get: { Defaults[.menubarIcon] },
                    set: { Defaults[.menubarIcon] = $0 }
                ))
                Defaults.Toggle("Open notch on hover", key: .openNotchOnHover)
                if openNotchOnHover {
                    Slider(value: $minimumHoverDuration, in: 0...1, step: 0.1) {
                        HStack {
                            Text("Hover delay")
                            Spacer()
                            Text("\(minimumHoverDuration, specifier: "%.1f")s")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onChange(of: minimumHoverDuration) {
                        NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
                    }
                }
                Toggle(isOn: $peekOnHover) {
                    Text("Peek when you hover")
                    Text("The notch grows a little to show the song before it opens.")
                }
                Defaults.Toggle("Haptic feedback", key: .enableHaptics)
            }

            MoreOptions("general") {
                displays
                gestures
                Section("Window") {
                    Toggle("Reopen the last tab", isOn: $coordinator.openLastTabByDefault)
                    Defaults.Toggle("Bigger hover area", key: .extendHoverArea)
                    Defaults.Toggle("Hide title bar", key: .hideTitleBar)
                    Defaults.Toggle("Show on the lock screen", key: .showOnLockScreen)
                    Defaults.Toggle("Hide from screen recordings", key: .hideFromScreenRecording)
                }
                Section("Keyboard shortcuts") {
                    KeyboardShortcuts.Recorder("Open or close the notch", name: .toggleNotchOpen)
                    KeyboardShortcuts.Recorder("Show what's playing", name: .toggleSneakPeek)
                    KeyboardShortcuts.Recorder("Start or pause the focus timer", name: .toggleFocusTimer)
                }
            }
        }
        .toolbar {
            Button("Quit NitNotch") { NSApp.terminate(nil) }
        }
        .onChange(of: openNotchOnHover) {
            // Without hover, a swipe is the only way to open the notch
            if !openNotchOnHover { enableGestures = true }
        }
    }

    private var displays: some View {
        Section("Displays") {
            Defaults.Toggle("Show on all displays", key: .showOnAllDisplays)
                .onChange(of: showOnAllDisplays) {
                    NotificationCenter.default.post(name: .showOnAllDisplaysChanged, object: nil)
                }
            Picker("Preferred display", selection: $coordinator.preferredScreenUUID) {
                ForEach(screens, id: \.uuid) { screen in
                    Text(screen.name).tag(screen.uuid as String?)
                }
            }
            .onChange(of: NSScreen.screens) { screens = Self.currentScreens() }
            .disabled(showOnAllDisplays)
            Defaults.Toggle("Follow the active display", key: .automaticallySwitchDisplay)
                .onChange(of: automaticallySwitchDisplay) {
                    NotificationCenter.default.post(name: .automaticallySwitchDisplayChanged, object: nil)
                }
                .disabled(showOnAllDisplays)
        }
    }

    private var gestures: some View {
        Section {
            Defaults.Toggle("Swipe to open and close", key: .enableGestures)
                .disabled(!openNotchOnHover)
            if enableGestures {
                Defaults.Toggle("Swipe up to close", key: .closeGestureEnabled)
                Slider(value: $gestureSensitivity, in: 100...300, step: 100) {
                    HStack {
                        Text("Sensitivity")
                        Spacer()
                        Text(gestureSensitivity == 100 ? "High" : gestureSensitivity == 200 ? "Medium" : "Low")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text("Gestures")
        } footer: {
            Text("Two-finger swipe down on the notch opens it, swipe up closes it. Always on when hover is off.")
                .foregroundStyle(.secondary)
                .font(.caption)
        }
    }

    private static func currentScreens() -> [(uuid: String, name: String)] {
        NSScreen.screens.compactMap { screen in
            guard let uuid = screen.displayUUID else { return nil }
            return (uuid, screen.localizedName)
        }
    }
}
