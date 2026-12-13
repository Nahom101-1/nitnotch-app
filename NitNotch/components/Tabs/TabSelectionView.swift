//
//  TabSelectionView.swift
//  NitNotch
//
//  The open notch's tabs: Now Playing, and the Tray and Calendar when they're turned on.
//

import Defaults
import SwiftUI

struct TabModel: Identifiable {
    let label: String
    let icon: String
    let view: NotchViews
    var id: String { label }
}

/// The tabs whose feature is on; Now Playing always is.
var enabledTabs: [TabModel] {
    var tabs = [TabModel(label: "Now Playing", icon: "music.note", view: .home)]
    if Defaults[.showShelf] { tabs.append(TabModel(label: "Tray", icon: "tray.fill", view: .shelf)) }
    if Defaults[.showCalendar] { tabs.append(TabModel(label: "Calendar", icon: "calendar", view: .calendar)) }
    return tabs
}

struct TabSelectionView: View {
    @ObservedObject private var coordinator = NotchCoordinator.shared
    @ObservedObject private var music = MusicManager.shared
    /// The selection pill slides between tabs.
    @Namespace private var pill

    var body: some View {
        let ink = music.ink
        HStack(spacing: 2) {
            ForEach(enabledTabs) { tab in
                let selected = coordinator.currentView == tab.view
                TabButton(label: tab.label, icon: tab.icon, selected: selected) {
                    withAnimation(NitMotion.quick) { coordinator.currentView = tab.view }
                }
                .frame(height: 22)
                .foregroundStyle(selected ? ink.primaryText : ink.secondaryText)
                .background {
                    if selected {
                        Capsule().fill(ink.surface)
                            .overlay(Capsule().strokeBorder(nitGlassEdge, lineWidth: 0.8))
                            .matchedGeometryEffect(id: "pill", in: pill)
                    }
                }
            }
        }
    }
}
