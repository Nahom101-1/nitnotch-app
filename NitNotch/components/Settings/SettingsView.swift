//
//  SettingsView.swift
//  NitNotch
//
//  The settings window: a sidebar of pages and the chosen page.
//

import Defaults
import SwiftUI

enum SettingsPageID: String, CaseIterable, Identifiable {
    case general, music, look, indicators, calendar, shelf, developer, about

    var id: Self { self }

    var title: String {
        switch self {
        case .general: "General"
        case .music: "Music"
        case .look: "Look"
        case .indicators: "Indicators"
        case .calendar: "Calendar"
        case .shelf: "Tray"
        case .developer: "Developer"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .music: "music.note"
        case .look: "paintbrush"
        case .indicators: "dial.medium"
        case .calendar: "calendar"
        case .shelf: "tray.full"
        case .developer: "terminal"
        case .about: "info.circle"
        }
    }
}

/// Which page Settings shows; set before opening it to land on a specific page.
@MainActor
final class SettingsNavigation: ObservableObject {
    static let shared = SettingsNavigation()
    @Published var page: SettingsPageID = .general
}

struct SettingsView: View {
    @ObservedObject private var navigation = SettingsNavigation.shared
    // Read so an accent change re-tints the window without rebuilding it
    @Default(.useCustomAccentColor) private var useCustomAccentColor
    @Default(.customAccentColorData) private var customAccentColorData

    var body: some View {
        NavigationSplitView {
            List(SettingsPageID.allCases, selection: $navigation.page) { page in
                Label(page.title, systemImage: page.symbol)
                    .tag(page)
            }
            .navigationSplitViewColumnWidth(190)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            switch navigation.page {
            case .general: GeneralSettings()
            case .music: MusicSettings()
            case .look: LookSettings()
            case .indicators: IndicatorsSettings()
            case .calendar: CalendarSettings()
            case .shelf: ShelfSettings()
            case .developer: DeveloperSettings()
            case .about: AboutSettings()
            }
        }
        .frame(minWidth: 660, minHeight: 480)
        .tint(.effectiveAccent)
    }
}

#Preview {
    SettingsView()
}
