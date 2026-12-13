//
//  MusicSlotConfigurationView.swift
//  NitNotch
//
//  Settings → Music: what the player's five control positions hold. A preview of the row
//  on top, one menu per position below.
//

import Defaults
import SwiftUI

struct MusicSlotConfigurationView: View {
    @Default(.musicControlSlots) private var slots

    private static let positions = ["Far left", "Left", "Middle", "Right", "Far right"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            preview
            ForEach(Self.positions.indices, id: \.self) { index in
                Picker(Self.positions[index], selection: binding(index)) {
                    Text(MusicControlButton.none.label).tag(MusicControlButton.none)
                    Divider()
                    ForEach(MusicControlButton.pickerOptions) { option in
                        Label(option.label, systemImage: option.iconName).tag(option)
                    }
                }
            }
            HStack {
                Spacer()
                Button("Reset") {
                    withAnimation(NitMotion.quick) { slots = MusicControlButton.defaultLayout }
                }
                .disabled(slots == MusicControlButton.defaultLayout)
            }
        }
    }

    /// The row as the player shows it, empty positions as faint dots.
    private var preview: some View {
        HStack(spacing: 10) {
            ForEach(Self.positions.indices, id: \.self) { index in
                let button = value(index)
                ZStack {
                    Circle().fill(button == .playPause ? Color.accentColor : Color.primary.opacity(button == .none ? 0.04 : 0.1))
                    if button == .none {
                        Circle().fill(Color.primary.opacity(0.2)).frame(width: 5, height: 5)
                    } else {
                        Image(systemName: button.iconName)
                            .font(.system(size: button.prefersLargeScale ? 16 : 13, weight: .semibold))
                            .foregroundStyle(button == .playPause ? Color.white : Color.primary)
                    }
                }
                .frame(width: button.prefersLargeScale ? 44 : 36, height: button.prefersLargeScale ? 44 : 36)
                .help(button.label)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .animation(NitMotion.quick, value: slots)
    }

    private func value(_ index: Int) -> MusicControlButton {
        index < slots.count ? slots[index] : .none
    }

    private func binding(_ index: Int) -> Binding<MusicControlButton> {
        Binding(get: { value(index) }) { new in
            var next = slots
            while next.count < Self.positions.count { next.append(.none) }
            // A button appears once: choosing it here empties its old position
            if new != .none, let old = next.firstIndex(of: new), old != index { next[old] = .none }
            next[index] = new
            slots = next
        }
    }
}
