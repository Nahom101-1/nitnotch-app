//
//  TabButton.swift
//  NitNotch
//
//  Created by Hugo Persson on 2024-08-24.
//

import SwiftUI

struct TabButton: View {
    let label: String
    let icon: String
    let selected: Bool
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            // The semibold width is always reserved, so selecting a tab doesn't nudge the others
            ZStack {
                Text(label).font(.system(size: 11, weight: .semibold)).hidden()
                Text(label).font(.system(size: 11, weight: selected ? .semibold : .medium))
            }
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 8)
                .frame(maxHeight: .infinity)
                .contentShape(Capsule())
        }
        .buttonStyle(PlainButtonStyle())
    }
}

#Preview {
    TabButton(label: "Shelf", icon: "tray.fill", selected: true) {
        print("Tapped")
    }
}
