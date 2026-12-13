//
//  OpenNotchHUD.swift
//  NitNotch
//
//  Created by Alexander on 2024-11-23.
//  Restyled for NitNotch: a symbol, a thin draggable level and a mono readout in the
//  notch's ink, replacing the header controls while it shows.
//

import SwiftUI
import Defaults

struct OpenNotchHUD: View {
    @EnvironmentObject var vm: NotchViewModel
    @ObservedObject var music = MusicManager.shared
    @Binding var type: SneakContentType
    @Binding var value: CGFloat
    @Binding var icon: String
    @Default(.showOpenNotchHUDPercentage) var showPercentage

    var body: some View {
        let ink = music.ink
        HStack(spacing: NitTheme.Space.s) {
            symbol
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(ink.primaryText)
                .frame(width: 18)

            if type == .mic {
                Text(value > 0 ? "On" : "Muted")
                    .font(NitTheme.mono(NitTheme.Size.data))
                    .foregroundStyle(ink.secondaryText)
                    .fixedSize()
            } else {
                NitLevelBar(value: $value, ink: ink) { updateSystemValue($0) }
                    .frame(width: showPercentage ? 72 : 104)
                if showPercentage {
                    Text("\(Int((value * 100).rounded()))")
                        .font(NitTheme.mono(NitTheme.Size.data))
                        .monospacedDigit()
                        .foregroundStyle(ink.secondaryText)
                        .frame(width: 24, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, NitTheme.Space.xs)
        .frame(height: 26)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityName)
        .accessibilityValue(type == .mic ? (value > 0 ? "On" : "Muted") : "\(Int(value * 100)) percent")
    }

    @ViewBuilder
    private var symbol: some View {
        switch type {
        case .volume:
            Image(systemName: icon.isEmpty ? speakerSymbol(value) : icon)
                .contentTransition(.symbolEffect(.replace))
        case .brightness:
            Image(systemName: "sun.max.fill")
        case .backlight:
            Image(systemName: value > 0.5 ? "light.max" : "light.min")
                .contentTransition(.symbolEffect(.replace))
        case .mic:
            Image(systemName: value > 0 ? "mic" : "mic.slash")
                .contentTransition(.symbolEffect(.replace))
        default:
            EmptyView()
        }
    }

    private var accessibilityName: String {
        switch type {
        case .volume: return "Volume"
        case .brightness: return "Brightness"
        case .backlight: return "Keyboard backlight"
        case .mic: return "Microphone"
        default: return ""
        }
    }

    private func speakerSymbol(_ value: CGFloat) -> String {
        switch value {
        case 0: return "speaker.slash.fill"
        case ..<0.33: return "speaker.wave.1.fill"
        case ..<0.66: return "speaker.wave.2.fill"
        default: return "speaker.wave.3.fill"
        }
    }

    private func updateSystemValue(_ newVal: CGFloat) {
        switch type {
        case .volume:
            VolumeManager.shared.setAbsolute(Float32(newVal))
        case .brightness:
            BrightnessManager.shared.setAbsolute(value: Float32(newVal))
        default:
            break
        }
    }
}

/// A thin level you can drag; it thickens a little while held.
struct NitLevelBar: View {
    @Binding var value: CGFloat
    var ink: CoverPalette
    var onChange: (CGFloat) -> Void

    @State private var dragging = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(ink.surface)
                Capsule()
                    .fill(ink.primaryText)
                    .frame(width: geo.size.width * min(max(value, 0), 1))
            }
            .frame(height: dragging ? 6 : 4)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        dragging = true
                        value = min(max(gesture.location.x / geo.size.width, 0), 1)
                        onChange(value)
                    }
                    .onEnded { _ in dragging = false }
            )
        }
        .frame(height: 14)
        .animation(NitMotion.quick, value: dragging)
    }
}

#Preview {
    OpenNotchHUD(type: .constant(.volume), value: .constant(0.5), icon: .constant(""))
        .environmentObject(NotchViewModel())
        .padding()
        .background(Color.black)
}
