//
//  TabSelectionView.swift
//  NitNotch
//
//  Created by Hugo Persson on 2024-08-25.
//

import Defaults
import SwiftUI

struct TabModel: Identifiable {
    let id = UUID()
    let label: String
    let icon: String
    let view: NotchViews
}

let tabs = [
    TabModel(label: "Now Playing", icon: "music.note", view: .home),
    TabModel(label: "Shelf", icon: "tray.fill", view: .shelf),
    TabModel(label: "Calendar", icon: "calendar", view: .calendar)
]

/// Tabs whose feature is turned on; Now Playing is always available.
var enabledTabs: [TabModel] {
    tabs.filter { tab in
        switch tab.view {
        case .home: return true
        case .shelf: return Defaults[.showShelf]
        case .calendar: return Defaults[.showCalendar]
        }
    }
}

struct TabSelectionView: View {
    @ObservedObject var coordinator = NotchCoordinator.shared
    @ObservedObject var musicManager = MusicManager.shared
    @Namespace var animation

    var body: some View {
        let ink = musicManager.ink
        HStack(spacing: 2) {
            ForEach(enabledTabs) { tab in
                TabButton(label: tab.label, icon: tab.icon, selected: coordinator.currentView == tab.view) {
                    withAnimation(NitMotion.quick) {
                        coordinator.currentView = tab.view
                    }
                }
                .frame(height: 22)
                .foregroundStyle(tab.view == coordinator.currentView ? ink.primaryText : ink.secondaryText)
                .background {
                    if tab.view == coordinator.currentView {
                        Capsule()
                            .fill(ink.surface)
                            .matchedGeometryEffect(id: "capsule", in: animation)
                    }
                }
            }
        }
    }
}

#Preview {
    NotchHeader().environmentObject(NotchViewModel())
}
