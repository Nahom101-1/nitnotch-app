//
//  SettingsView.swift
//  NitNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//  NitNotch: seven pages, everyday settings first, the rest under "More options".
//

import Defaults
import SwiftUI

enum SettingsPageID: String, CaseIterable, Identifiable {
    case general, music, look, indicators, calendar, shelf, developer, licence, about

    var id: Self { self }

    /// The pages this build shows: Licence only when it sells licences.
    @MainActor static var visible: [SettingsPageID] {
        allCases.filter { $0 != .licence || LicenceStore.shared.config.isConfigured }
    }

    var title: String {
        switch self {
        case .general: "General"
        case .music: "Music"
        case .look: "Look"
        case .indicators: "Indicators"
        case .calendar: "Calendar"
        case .shelf: "Tray"
        case .developer: "Developer"
        case .licence: "Licence"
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
        case .licence: "key"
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
            List(SettingsPageID.visible, selection: $navigation.page) { page in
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
            case .licence: LicenceSettings()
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
