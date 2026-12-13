//
//  NotchHeader.swift
//  NitNotch
//
//  Created by Harsh Vardhan  Goswami  on 04/08/24.
//  Restyled for NitNotch: tabs left, quiet icon controls and battery right, all in the
//  notch's ink.
//

import Defaults
import SwiftUI

struct NotchHeader: View {
    @EnvironmentObject var vm: NotchViewModel
    @ObservedObject var coordinator = NotchCoordinator.shared
    @StateObject var tvm = ShelfStateViewModel.shared
    @ObservedObject var musicManager = MusicManager.shared
    @Default(.showMirror) var showMirror
    @Default(.settingsIconInNotch) var showSettings
    @Default(.showBatteryIndicator) var showBattery
    @Default(.showOpenNotchHUD) var showOpenNotchHUD

    var body: some View {
        HStack(spacing: 0) {
            HStack {
                if (!tvm.isEmpty || coordinator.alwaysShowTabs || Defaults[.showCalendar]) && enabledTabs.count > 1 {
                    TabSelectionView()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if vm.notchState == .open {
                Rectangle()
                    // The cover wash keeps the hardware-notch band black itself; a painted
                    // notch here sits lower than the real camera housing and shows on colour
                    .fill(!musicManager.isMusicActive && NSScreen.screen(withUUID: coordinator.selectedScreenUUID)?.safeAreaInsets.top ?? 0 > 0 ? .black : .clear)
                    .frame(width: vm.closedNotchSize.width)
                    .mask {
                        NotchShape()
                    }
            }

            HStack(spacing: NitTheme.Space.xs) {
                if vm.notchState == .open {
                    if isHUDType(coordinator.sneakPeek.type) && coordinator.sneakPeek.show && showOpenNotchHUD {
                        OpenNotchHUD(type: $coordinator.sneakPeek.type, value: $coordinator.sneakPeek.value, icon: $coordinator.sneakPeek.icon)
                            .transition(.opacity)
                    } else {
                        Group {
                            FocusTimerButton()
                            if showMirror {
                                NotchIconButton(symbol: "web.camera", label: "Mirror") {
                                    vm.toggleCameraPreview()
                                }
                            }
                            if showSettings {
                                NotchIconButton(symbol: "gearshape", label: "Settings") {
                                    SettingsWindowController.shared.showWindow()
                                }
                            }
                            if showBattery {
                                NotchBattery()
                            }
                        }
                        .transition(.opacity)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .animation(NitMotion.quick, value: coordinator.sneakPeek.show)
        }
        .opacity(vm.notchState == .closed ? 0 : 1)
    }

    func isHUDType(_ type: SneakContentType) -> Bool {
        switch type {
        case .volume, .brightness, .backlight, .mic:
            return true
        default:
            return false
        }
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

#Preview {
    NotchHeader().environmentObject(NotchViewModel())
}
