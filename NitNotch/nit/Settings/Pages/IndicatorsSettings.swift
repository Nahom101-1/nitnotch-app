//
//  IndicatorsSettings.swift
//  NitNotch
//
//  Volume and brightness HUDs, battery, Bluetooth and the focus timer: everything
//  the notch shows on its own.
//

import Defaults
import SwiftUI

struct IndicatorsSettings: View {
    @Default(.hudReplacement) var hudReplacement
    @Default(.optionKeyAction) var optionKeyAction
    @Default(.showOpenNotchHUD) var showOpenNotchHUD
    @Default(.focusTimerMinutes) var focusTimerMinutes
    @State private var accessibilityAuthorized = false

    var body: some View {
        SettingsPage(title: "Indicators", symbol: "dial.medium.fill",
                     subtitle: "Volume, brightness, battery and Bluetooth in the notch.", tint: .orange) {
            Section {
                Defaults.Toggle("Replace the system volume and brightness HUD", key: .hudReplacement)
                    .disabled(!accessibilityAuthorized)
                if !accessibilityAuthorized {
                    HStack {
                        Text("Needs Accessibility access.")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Allow Access") {
                            XPCHelperClient.shared.requestAccessibilityAuthorization()
                        }
                        .nitGlassButton(prominent: true)
                    }
                }
                Defaults.Toggle("Battery indicator", key: .showBatteryIndicator)
                Defaults.Toggle("Charging and unplugging alerts", key: .showPowerStatusNotifications)
                Defaults.Toggle("Bluetooth audio connections", key: .showBudsConnected)
            }

            MoreOptions("indicators") {
                Section("HUD") {
                    Defaults.Toggle("Show in the open notch", key: .showOpenNotchHUD)
                    Defaults.Toggle("Percentage in the open notch", key: .showOpenNotchHUDPercentage)
                        .disabled(!showOpenNotchHUD)
                    Picker("⌥ + media keys", selection: $optionKeyAction) {
                        ForEach(OptionKeyAction.allCases) { action in
                            Text(action.rawValue).tag(action)
                        }
                    }
                }
                .disabled(!hudReplacement)
                Section("Battery") {
                    Defaults.Toggle("Percentage", key: .showBatteryPercentage)
                    Defaults.Toggle("Charging icons", key: .showPowerStatusIcons)
                }
                Section("Focus timer") {
                    Stepper(value: $focusTimerMinutes, in: 5...120, step: 5) {
                        HStack {
                            Text("Length")
                            Spacer()
                            Text("\(focusTimerMinutes) min")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .task {
            accessibilityAuthorized = await XPCHelperClient.shared.isAccessibilityAuthorized()
        }
        .onAppear { XPCHelperClient.shared.startMonitoringAccessibilityAuthorization() }
        .onDisappear { XPCHelperClient.shared.stopMonitoringAccessibilityAuthorization() }
        .onReceive(NotificationCenter.default.publisher(for: .accessibilityAuthorizationChanged)) { notification in
            if let granted = notification.userInfo?["granted"] as? Bool {
                accessibilityAuthorized = granted
            }
        }
    }
}
