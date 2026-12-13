//
//  CoverWash.swift
//  NitNotch
//
//  Notch background. On the open Now Playing tab it washes from black at the
//  top (so it merges with the camera housing) into the cover's own colour.
//

import SwiftUI

struct CoverWash: View {
    @EnvironmentObject var vm: NotchViewModel
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var coordinator = NotchCoordinator.shared

    private var isActive: Bool {
        vm.notchState == .open && musicManager.isMusicActive
    }

    /// Fraction of the open notch level with the menu bar row; kept pure black so the
    /// camera housing blends in and the colour starts exactly where the menu bar ends.
    private var notchBand: CGFloat {
        guard vm.notchSize.height > 0 else { return 0.15 }
        let band = max(vm.closedNotchSize.height, getMenuBarHeight(screenUUID: vm.screenUUID))
        return min(max(band / vm.notchSize.height, 0.05), 0.4)
    }

    /// Full strength on Now Playing; a quieter wash behind the other tabs.
    private var strength: Double { coordinator.currentView == .home ? 1 : 0.5 }

    var body: some View {
        let palette = musicManager.coverPalette
        ZStack {
            Color.black
            if isActive {
                ZStack {
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0),
                            .init(color: .black, location: notchBand),
                            .init(color: palette.background, location: min(notchBand + 0.45, 1)),
                            .init(color: palette.background, location: 1),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                    // Pre-blurred off the main thread (a live blur here made song changes stutter)
                    if let texture = musicManager.coverRender?.texture {
                        Image(nsImage: texture)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .opacity(0.16)
                            .mask(LinearGradient(
                                stops: [.init(color: .clear, location: notchBand), .init(color: .black, location: 0.7)],
                                startPoint: .top, endPoint: .bottom
                            ))
                    }
                }
                .opacity(strength)
                .transition(.opacity)
            }
        }
        .clipped()
        .animation(NitTheme.openSpring, value: isActive)
        .animation(NitTheme.openSpring, value: palette)
        .animation(NitTheme.openSpring, value: strength)
    }
}

extension MusicManager {
    /// Something is playing or was paused recently enough to keep the player around.
    var isMusicActive: Bool { isPlaying || !isPlayerIdle }

    /// Colours for anything drawn in the open notch: the cover's while music is around,
    /// moonlight on black otherwise. Views read this instead of picking system greys.
    var ink: CoverPalette { isMusicActive ? coverPalette : .neutral }
}
