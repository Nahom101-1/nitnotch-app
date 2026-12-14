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
    @Default(.notchHeightMode) var notchHeightMode
    @Default(.colorMode) var colorMode
    @Default(.motionIntensity) var motionIntensity
    @Default(.christmasTheme) var christmasTheme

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

            NotchMaterialSection()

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

            Section {
                Defaults.Toggle("Christmas", key: .christmasTheme)
                if christmasTheme && FestiveSeason.isActive(on: .now) {
                    HStack {
                        Button("Send the sleigh") { FestiveCenter.shared.sendSleigh(opening: true) }
                        Button("Open the present") { FestiveGreeter.shared.present() }
                    }
                    .disabled(motionIntensity == .minimal)
                }
            } footer: {
                Text("Lights under the notch, a tree counting down to Christmas, snow you can push around and a sleigh once a day. From 1 December to 6 January.")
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
        Group {
            ForEach(NSScreen.screens, id: \.self) { screen in
                DisplayNotchSection(screen: screen, multiple: NSScreen.screens.count > 1)
            }
            if NSScreen.screens.contains(where: { if case .notch = DisplayShape.of($0) { true } else { false } }) {
                Section {
                    Picker("Height on a real notch", selection: $notchHeightMode) {
                        Text("Match the notch").tag(WindowHeightMode.matchRealNotchSize)
                        Text("Match the menu bar").tag(WindowHeightMode.matchMenuBar)
                    }
                    .onChange(of: notchHeightMode) {
                        NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
                    }
                }
            }
        }
    }
}

/// One display's notch: what NitNotch found there, the style, a fine-tune and a drawing.
private struct DisplayNotchSection: View {
    let screen: NSScreen
    let multiple: Bool
    @Default(.notchStyles) private var styles
    @Default(.notchHeightAdjust) private var adjusts

    private var uuid: String { screen.displayUUID ?? "" }

    var body: some View {
        let shape = DisplayShape.of(screen)
        let style = styles[uuid] ?? .automatic
        let geometry = notchGeometry(screenUUID: uuid)
        Section {
            HStack {
                NotchSketch(geometry: geometry)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(found(shape)).font(.callout)
                    Text("\(Int(geometry.size.width)) × \(Int(geometry.size.height)) pt")
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            Picker("Style", selection: Binding(get: { style }, set: { styles[uuid] = $0 == .automatic ? nil : $0; changed() })) {
                ForEach(NotchStyle.allCases) { option in
                    Text(option == .automatic ? "Automatic (\(automatic(shape)))" : option.label).tag(option)
                }
            }
            Slider(value: Binding(get: { adjusts[uuid] ?? 0 },
                                  set: { adjusts[uuid] = $0 == 0 ? nil : $0; changed() }),
                   in: -4...4, step: 1) {
                Text("Height")
            } minimumValueLabel: {
                Text("Lower").font(.caption)
            } maximumValueLabel: {
                Text("Taller").font(.caption)
            }
        } header: {
            Text(multiple ? "Notch on \(screen.localizedName)" : "Notch")
        }
    }

    private func found(_ shape: DisplayShape) -> String {
        switch shape {
        case .notch: "Has a camera notch"
        case .cameraCutout: "Has a camera cutout"
        case .none: "No notch: NitNotch adds one"
        }
    }

    private func automatic(_ shape: DisplayShape) -> String {
        if case .cameraCutout = shape { return "floating pill" }
        return "notch"
    }

    private func changed() {
        NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
    }
}

/// The notch as it sits on the menu bar, drawn to scale.
private struct NotchSketch: View {
    let geometry: NotchGeometry

    var body: some View {
        let scale: CGFloat = 0.5
        let r = cornerRadiusInsets.closed
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(LinearGradient(colors: [.indigo.opacity(0.7), .purple.opacity(0.5)], startPoint: .top, endPoint: .bottom))
            Rectangle().fill(.white.opacity(0.85)).frame(height: 24 * scale)
            Color.black
                .frame(width: (geometry.size.width + 2 * r.bottom) * scale, height: geometry.size.height * scale)
                .clipShape(NotchShape(topCornerRadius: r.top * scale, bottomCornerRadius: r.bottom * scale,
                                      floating: geometry.kind == .pill))
                .padding(.top, geometry.topInset * scale)
        }
        .frame(width: 180, height: 44)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .animation(NitMotion.quick, value: geometry)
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

/// What the notch is made of, and how see-through.
private struct NotchMaterialSection: View {
    @Default(.notchMaterial) private var material
    @Default(.glassStrength) private var strength
    @Default(.glassTint) private var tint
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Section {
            Picker("Material", selection: $material.animation(NitMotion.quick)) {
                ForEach(NotchMaterial.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            MaterialPreview(look: GlassLook.look(material, strength: strength))
            if material != .solid {
                Slider(value: $strength, in: 0...1) {
                    Text("See-through")
                } minimumValueLabel: {
                    Image(systemName: "circle.fill").font(.caption).foregroundStyle(.secondary)
                } maximumValueLabel: {
                    Image(systemName: "circle.dotted").font(.caption).foregroundStyle(.secondary)
                }
                Toggle(isOn: $tint) {
                    Text("Tint with the album")
                    Text("The glass picks up the colour of the song that's playing.")
                }
            }
        } header: {
            Text("Notch material")
        } footer: {
            Text(material == .solid
                 ? "Solid black, like the camera housing."
                 : reduceTransparency
                 ? "Reduce transparency is on in Accessibility settings, so the notch stays solid black."
                 : "Liquid Glass: black through the top row, where the notch meets the screen edge, clearing towards the bottom so what's behind shows through.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}


/// A small open notch over a colourful backdrop, faded the way the real one is. The real
/// glass also blurs; this sketch only shows how dark each part is.
struct MaterialPreview: View {
    let look: GlassLook?

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [.orange, .pink, .purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay(alignment: .bottomLeading) {
                    Text("Your desktop")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(8)
                }
            NotchShape(topCornerRadius: 8, bottomCornerRadius: 16)
                .fill(look.map { LinearGradient(stops: NotchGlass.fade($0, solidUntil: 0.28), startPoint: .top, endPoint: .bottom) }
                      ?? LinearGradient(colors: [.black], startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .top) {
                    HStack {
                        Image(systemName: "music.note")
                        Spacer()
                        Image(systemName: "gearshape")
                    }
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.horizontal, 22)
                    .padding(.top, 7)
                }
                .overlay { if look != nil { GlassRim(shape: NotchShape(topCornerRadius: 8, bottomCornerRadius: 16)) } }
                .frame(width: 240, height: 84)
        }
        .frame(height: 112)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .animation(NitMotion.quick, value: look)
        .accessibilityHidden(true)
    }
}
