//
//  LookSettings.swift
//  NitNotch
//

import AVFoundation
import Defaults
import SwiftUI

struct LookSettings: View {
    @ObservedObject var coordinator = NotchCoordinator.shared
    @Default(.useCustomAccentColor) var useCustomAccentColor
    @Default(.mirrorShape) var mirrorShape
    @Default(.notchHeight) var notchHeight
    @Default(.notchHeightMode) var notchHeightMode
    @Default(.nonNotchHeight) var nonNotchHeight
    @Default(.nonNotchHeightMode) var nonNotchHeightMode
    @Default(.colorMode) var colorMode
    @Default(.motionIntensity) var motionIntensity

    @State private var customAccentColor: Color = .accentColor
    @State private var selectedPreset: PresetAccentColor?

    var body: some View {
        SettingsPage(title: "Look", symbol: "paintbrush.fill",
                     subtitle: "Colour, glow and what sits in the notch.", tint: .purple) {
            Section {
                NotchPreview()
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section {
                Picker("Notch colours", selection: $colorMode) {
                    ForEach(NotchColorMode.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Picker("Motion", selection: $motionIntensity) {
                    ForEach(MotionIntensity.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
            } footer: {
                Text(motionFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Accent colour", selection: $useCustomAccentColor) {
                    Text("System").tag(false)
                    Text("Custom").tag(true)
                }
                .pickerStyle(.segmented)
                if useCustomAccentColor {
                    accentSwatches
                }
            }

            Section {
                Defaults.Toggle("Album aura", key: .albumAura)
                Defaults.Toggle("Resting record when nothing plays", key: .showNotHumanFace)
                Toggle("Always show tabs", isOn: $coordinator.alwaysShowTabs)
                Defaults.Toggle("Settings button in the notch", key: .settingsIconInNotch)
            } footer: {
                Text("The aura is a click-through glow around the notch in the notch's colours.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            MoreOptions("look") {
                notchSize
                Section("Window") {
                    Defaults.Toggle("Shadow", key: .enableShadow)
                    Defaults.Toggle("Scale corner radius", key: .cornerRadiusScaling)
                }
                Section("Mirror") {
                    Defaults.Toggle("Camera mirror", key: .showMirror)
                        .disabled(AVCaptureDevice.default(for: .video) == nil)
                    Picker("Shape", selection: $mirrorShape) {
                        Text("Circle").tag(MirrorShapeEnum.circle)
                        Text("Square").tag(MirrorShapeEnum.rectangle)
                    }
                }
            }
        }
        .onAppear(perform: loadCustomColor)
    }

    // MARK: - Accent

    /// Presets on one shelf of glass, then any colour from the picker.
    private var accentSwatches: some View {
        HStack(spacing: 12) {
            NitGlassGroup(spacing: 8) {
                HStack(spacing: 10) {
                    ForEach(PresetAccentColor.allCases) { preset in
                        Button {
                            selectedPreset = preset
                            customAccentColor = preset.color
                            saveCustomColor(preset.color)
                        } label: {
                            Circle()
                                .fill(preset.color)
                                .frame(width: 24, height: 24)
                                .overlay {
                                    if selectedPreset == preset {
                                        Circle().strokeBorder(.white.opacity(0.85), lineWidth: 2).padding(3)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .help(preset.rawValue)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .nitGlass(in: Capsule(), fallback: Color(nsColor: .quaternarySystemFill))
            }
            Spacer()
            ColorPicker("Any colour", selection: Binding(
                get: { customAccentColor },
                set: { color in
                    customAccentColor = color
                    selectedPreset = nil
                    saveCustomColor(color)
                }
            ), supportsOpacity: false)
        }
        .padding(.vertical, 2)
    }

    private func saveCustomColor(_ color: Color) {
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: NSColor(color), requiringSecureCoding: false) {
            Defaults[.customAccentColorData] = data
        }
        if colorMode == .accent {
            MusicManager.shared.applyColors(from: MusicManager.shared.coverRender, mode: .accent)
        }
    }

    private var motionFooter: String {
        switch motionIntensity {
        case .full: "Springs with a little give; the record spins and the aura pulses."
        case .subtle: "Everything settles without bounce."
        case .minimal: "Quick fades only, and nothing moves on its own. Reduce Motion in System Settings does the same."
        }
    }

    private func loadCustomColor() {
        guard let data = Defaults[.customAccentColorData],
              let nsColor = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data)
        else { return }
        customAccentColor = Color(nsColor: nsColor)
        selectedPreset = PresetAccentColor.allCases.first { $0.matches(nsColor) }
    }

    // MARK: - Notch size

    private var notchSize: some View {
        Section("Notch height") {
            Picker("Displays with a notch", selection: $notchHeightMode) {
                Text("Match the real notch").tag(WindowHeightMode.matchRealNotchSize)
                Text("Match the menu bar").tag(WindowHeightMode.matchMenuBar)
                Text("Custom").tag(WindowHeightMode.custom)
            }
            .onChange(of: notchHeightMode) {
                notchHeight = notchHeightMode == .matchMenuBar ? 44 : 38
                NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
            }
            if notchHeightMode == .custom {
                Slider(value: $notchHeight, in: 15...45, step: 1) {
                    Text("Height: \(notchHeight, specifier: "%.0f") pt")
                }
                .onChange(of: notchHeight) {
                    NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
                }
            }
            Picker("Other displays", selection: $nonNotchHeightMode) {
                Text("Match the menu bar").tag(WindowHeightMode.matchMenuBar)
                Text("Match a real notch").tag(WindowHeightMode.matchRealNotchSize)
                Text("Custom").tag(WindowHeightMode.custom)
            }
            .onChange(of: nonNotchHeightMode) {
                nonNotchHeight = nonNotchHeightMode == .matchMenuBar ? 24 : 32
                NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
            }
            if nonNotchHeightMode == .custom {
                Slider(value: $nonNotchHeight, in: 0...40, step: 1) {
                    Text("Height: \(nonNotchHeight, specifier: "%.0f") pt")
                }
                .onChange(of: nonNotchHeight) {
                    NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
                }
            }
        }
    }
}

/// The macOS accent colours.
enum PresetAccentColor: String, CaseIterable, Identifiable {
    case blue = "Blue", purple = "Purple", pink = "Pink", red = "Red"
    case orange = "Orange", yellow = "Yellow", green = "Green", graphite = "Graphite"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .blue: Color(red: 0.0, green: 0.478, blue: 1.0)
        case .purple: Color(red: 0.686, green: 0.322, blue: 0.871)
        case .pink: Color(red: 1.0, green: 0.176, blue: 0.333)
        case .red: Color(red: 1.0, green: 0.271, blue: 0.227)
        case .orange: Color(red: 1.0, green: 0.584, blue: 0.0)
        case .yellow: Color(red: 1.0, green: 0.8, blue: 0.0)
        case .green: Color(red: 0.4, green: 0.824, blue: 0.176)
        case .graphite: Color(red: 0.557, green: 0.557, blue: 0.576)
        }
    }

    func matches(_ other: NSColor) -> Bool {
        guard let a = NSColor(color).usingColorSpace(.sRGB), let b = other.usingColorSpace(.sRGB) else { return false }
        return abs(a.redComponent - b.redComponent) < 0.01
            && abs(a.greenComponent - b.greenComponent) < 0.01
            && abs(a.blueComponent - b.blueComponent) < 0.01
    }
}
