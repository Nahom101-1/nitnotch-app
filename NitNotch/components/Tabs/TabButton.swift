//
//  TabButton.swift
//  NitNotch
//
//  A tab in the open notch's header, as an icon: labels didn't fit beside the camera
//  housing on the compact notch. The name shows on hover and to VoiceOver.
//

import SwiftUI

struct TabButton: View {
    let label: String
    let icon: String
    let selected: Bool
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: selected ? .semibold : .medium))
                .frame(width: 30)
                .frame(maxHeight: .infinity)
                .contentShape(Capsule())
        }
        .buttonStyle(PlainButtonStyle())
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

#Preview {
    TabButton(label: "Tray", icon: "tray.fill", selected: true) {}
}
