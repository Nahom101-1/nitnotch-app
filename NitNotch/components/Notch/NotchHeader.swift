//
//  NotchHeader.swift
//  NitNotch
//
//  The open notch's top row: tabs on the left, the camera housing's width kept clear in
//  the middle, quiet controls on the right (timer, mirror, settings). A volume or
//  brightness change shows its level there for a moment instead.
//

import Defaults
import SwiftUI

struct NotchHeader: View {
    @EnvironmentObject var vm: NotchViewModel
    @ObservedObject private var coordinator = NotchCoordinator.shared
    @ObservedObject private var tray = ShelfStateViewModel.shared
    @ObservedObject private var music = MusicManager.shared
    @ObservedObject private var camera = WebcamManager.shared
    @Default(.showMirror) private var showMirror
    @Default(.settingsIconInNotch) private var showSettings
    @Default(.showOpenNotchHUD) private var showLevels
    @Default(.showCalendar) private var showCalendar

    private var showsTabs: Bool {
        enabledTabs.count > 1 && (!tray.isEmpty || coordinator.alwaysShowTabs || showCalendar)
    }

    /// A level (volume, brightness, keyboard light, microphone) is showing in the header.
    private var showsLevel: Bool {
        guard showLevels, coordinator.sneakPeek.show else { return false }
        switch coordinator.sneakPeek.type {
        case .volume, .brightness, .backlight, .mic: return true
        default: return false
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            Group { if showsTabs { TabSelectionView() } }
                .frame(maxWidth: .infinity, alignment: .leading)

            // The camera housing: kept black while there's no song colour around it (the
            // wash keeps it black otherwise); nothing goes here
            NotchShape()
                .fill(!music.isMusicActive && vm.notchKind == .hardwareNotch ? Color.black : .clear)
                .frame(width: vm.closedNotchSize.width)

            HStack(spacing: NitTheme.Space.xs) {
                if showsLevel {
                    OpenNotchHUD(type: $coordinator.sneakPeek.type, value: $coordinator.sneakPeek.value,
                                 icon: $coordinator.sneakPeek.icon)
                        .transition(.opacity)
                } else {
                    Group {
                        FocusTimerButton()
                        if showMirror && camera.cameraAvailable {
                            NotchIconButton(symbol: "camera", label: "Mirror and lyric selfie") { vm.toggleCameraPreview() }
                        }
                        if showSettings {
                            NotchIconButton(symbol: "gearshape", label: "Settings") {
                                SettingsWindowController.shared.showWindow()
                            }
                        }
                    }
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .animation(NitMotion.quick, value: coordinator.sneakPeek.show)
        }
        .opacity(vm.notchState == .open ? 1 : 0)
    }
}

/// A borderless header control: the symbol brightens and gets a faint surface on hover.
struct NotchIconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    @ObservedObject private var music = MusicManager.shared
    @State private var hovering = false

    var body: some View {
        let ink = music.ink
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(hovering ? ink.primaryText : ink.secondaryText)
                .frame(width: 26, height: 26)
                .background(Circle().fill(ink.surface.opacity(hovering ? 1 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleButtonStyle())
        .help(label)
        .accessibilityLabel(label)
        .onHover { hovering = $0 }
        .animation(NitMotion.quick, value: hovering)
    }
}
