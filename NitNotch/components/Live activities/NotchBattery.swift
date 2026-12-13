//
//  NotchBattery.swift
//  NitNotch
//
//  The battery in the open notch header: a drawn cell in the notch's ink with an
//  optional mono percentage, and a small popover with the details.
//

import Defaults
import SwiftUI

/// A battery cell drawn to sit with the rest of the header, not a system symbol.
struct BatteryCell: View {
    var level: Float
    var isCharging: Bool
    var isPluggedIn: Bool
    var isInLowPowerMode: Bool
    var ink: CoverPalette

    private let size = CGSize(width: 22, height: 11)

    /// Colour only says something when something is worth saying.
    private var fill: Color {
        if isInLowPowerMode { return NitTheme.ember }
        if level <= 20 && !isCharging && !isPluggedIn { return NitTheme.coral }
        if isCharging { return NitTheme.mint }
        return ink.primaryText
    }

    var body: some View {
        HStack(spacing: 1) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .strokeBorder(ink.secondaryText, lineWidth: 1)
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(fill)
                    .frame(width: max(1.5, (size.width - 4) * CGFloat(min(max(level, 0), 100)) / 100))
                    .padding(2)
            }
            .frame(width: size.width, height: size.height)
            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(ink.secondaryText)
                .frame(width: 1.5, height: 4)
        }
        .animation(NitMotion.quick, value: level)
        .animation(NitMotion.quick, value: fill)
    }
}

/// The header battery: percentage, cell, and a details popover on click.
struct NotchBattery: View {
    @EnvironmentObject var vm: NotchViewModel
    @ObservedObject var battery = BatteryStatusViewModel.shared
    @ObservedObject var music = MusicManager.shared
    @Default(.showBatteryPercentage) var showPercentage
    @Default(.showPowerStatusIcons) var showPowerIcons

    @State private var showDetails = false

    var body: some View {
        let ink = music.ink
        Button {
            showDetails.toggle()
        } label: {
            HStack(spacing: NitTheme.Space.xs) {
                if showPowerIcons && (battery.isCharging || battery.isPluggedIn) {
                    Image(systemName: battery.isCharging ? "bolt.fill" : "powerplug.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(ink.primaryText)
                        .transition(.opacity)
                }
                if showPercentage {
                    Text("\(Int(battery.levelBattery))%")
                        .font(NitTheme.mono(NitTheme.Size.data))
                        .monospacedDigit()
                        .foregroundStyle(ink.secondaryText)
                }
                BatteryCell(level: battery.levelBattery, isCharging: battery.isCharging,
                            isPluggedIn: battery.isPluggedIn, isInLowPowerMode: battery.isInLowPowerMode,
                            ink: ink)
            }
            .padding(.horizontal, NitTheme.Space.xs)
            .frame(height: 26)
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel("Battery \(Int(battery.levelBattery)) percent")
        .popover(isPresented: $showDetails, arrowEdge: .bottom) {
            BatteryDetails(battery: battery) { showDetails = false }
        }
        .onChange(of: showDetails) {
            vm.isBatteryPopoverActive = showDetails
        }
    }
}

private struct BatteryDetails: View {
    @ObservedObject var battery: BatteryStatusViewModel
    var dismiss: () -> Void
    @Environment(\.openURL) private var openURL

    private var status: String {
        if battery.isCharging { return "Charging" }
        if battery.isPluggedIn {
            return battery.levelBattery >= 80 ? "Plugged in · charging on hold" : "Plugged in"
        }
        return "On battery"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NitTheme.Space.m) {
            Text("Battery").nitLabel(.secondary)
            Text("\(Int(battery.levelBattery))%")
                .font(NitTheme.titleSerif(40))
                .monospacedDigit()
            VStack(alignment: .leading, spacing: NitTheme.Space.xs) {
                row(status)
                if battery.timeToFullCharge > 0 { row("Full in \(battery.timeToFullCharge) min") }
                if battery.isInLowPowerMode { row("Low Power Mode") }
                row("Health \(Int(battery.maxCapacity))%")
            }
            Divider()
            Button("Battery Settings…") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.battery") {
                    openURL(url)
                }
                dismiss()
            }
            .buttonStyle(.link)
        }
        .padding(NitTheme.Space.l)
        .frame(width: 220, alignment: .leading)
    }

    private func row(_ text: String) -> some View {
        Text(text)
            .font(NitTheme.mono(NitTheme.Size.data))
            .foregroundStyle(.secondary)
    }
}

/// A slight press-in, the only feedback small notch controls need.
struct PressScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(NitMotion.quick, value: configuration.isPressed)
    }
}

#Preview {
    BatteryCell(level: 64, isCharging: false, isPluggedIn: false, isInLowPowerMode: false, ink: .neutral)
        .padding()
        .background(.black)
}
