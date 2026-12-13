//
//  CoverWash.swift
//  NitNotch
//
//  Notch background. On the open Now Playing tab it washes from black at the
//  top (so it merges with the camera housing) into the cover's own colour.
//

import AppKit
import Defaults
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

    /// Pure black down through the tab row: the open notch should look like it grows out of
    /// the camera housing, so colour only begins below the header.
    private var blackUntil: CGFloat {
        guard vm.notchSize.height > 0 else { return 0.25 }
        return min(notchBand + 28 / vm.notchSize.height, 0.45)
    }

    @Default(.notchMaterial) private var material
    @Default(.glassStrength) private var strength
    @Default(.glassTint) private var tintWithAlbum
    /// Accessibility → Display → Reduce transparency: the notch stays solid.
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// The glass to draw, if any. Open: always (unless solid). Closed: only where there's no
    /// camera housing to match (a floating pill, NitNotch's own notch); a real notch is black.
    private var glass: GlassLook? {
        let open = vm.notchState == .open
        guard !reduceTransparency, open || vm.notchKind != .hardwareNotch else { return nil }
        return GlassLook.look(material, strength: strength, closed: !open)
    }

    /// Full strength on Now Playing; a quieter wash behind the other tabs.
    private var washStrength: Double { coordinator.currentView == .home ? 1 : 0.5 }

    var body: some View {
        let palette = musicManager.coverPalette
        ZStack {
            if let glass {
                NotchGlass(look: glass,
                           tint: tintWithAlbum && musicManager.isMusicActive ? musicManager.coverPalette.background : nil,
                           // Black through the header row (pixels off, one with the camera
                           // housing), clearing towards the bottom; a pill floats free
                           solidUntil: vm.notchKind == .pill ? nil : (vm.notchState == .open ? blackUntil : 0))
                    .transition(.opacity)
            } else {
                Color.black
            }
            // On glass the album shows through the glass's tint instead (a wash here would sit
            // under the glass, unseen but still drawn)
            if isActive && glass == nil {
                ZStack {
                    // Over the black base: nothing at all through the tab row (it reads as the
                    // hardware), then an eased fade so no line shows where the colour begins
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .clear, location: blackUntil),
                            .init(color: palette.background.opacity(0.18), location: blackUntil + (1 - blackUntil) * 0.3),
                            .init(color: palette.background.opacity(0.55), location: blackUntil + (1 - blackUntil) * 0.65),
                            .init(color: palette.background.opacity(0.85), location: 1),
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
                                stops: [.init(color: .clear, location: blackUntil + 0.15), .init(color: .black, location: 0.9)],
                                startPoint: .top, endPoint: .bottom
                            ))
                    }
                }
                .opacity(washStrength)
                .transition(.opacity)
            }
        }
        .clipped()
        .animation(NitTheme.openSpring, value: isActive)
        .animation(NitTheme.openSpring, value: palette)
        .animation(NitTheme.openSpring, value: washStrength)
        .animation(NitMotion.quick, value: glass)
    }
}

extension MusicManager {
    /// Something is playing or was paused recently enough to keep the player around.
    var isMusicActive: Bool { isPlaying || !isPlayerIdle }

    /// Colours for anything drawn in the open notch: the cover's while music is around,
    /// moonlight on black otherwise. Views read this instead of picking system greys.
    var ink: CoverPalette { isMusicActive ? coverPalette : .neutral }
}

extension CoverPalette {
    /// A colour that stands out against a cover: the opposite hue of its main colour, vivid
    /// and bright. Grey and black-and-white covers have no hue to oppose, so they use their
    /// own vivid accent if they have one, else coral.
    static func contrast(for clusters: [ColorCluster]) -> NSColor {
        let fallback = NSColor(NitTheme.coral)
        let colourful = clusters.filter { $0.color.hsb.s >= 0.25 && $0.color.hsb.b >= 0.2 }
        guard let main = colourful.max(by: { $0.weight < $1.weight }) else { return fallback }
        let (h, s, _) = main.color.hsb
        // A cover that's mostly grey with one bright accent: that accent already pops
        let weightOfColour = colourful.reduce(0) { $0 + $1.weight }
        if weightOfColour < 0.25 { return NSColor(hue: h, saturation: max(s, 0.65), brightness: 0.95, alpha: 1) }
        let opposite = (h + 0.5).truncatingRemainder(dividingBy: 1)
        return NSColor(hue: opposite, saturation: min(max(s, 0.6), 0.85), brightness: 0.95, alpha: 1)
    }
}

extension MusicManager {
    /// The focus timer's ring: opposite the cover while music plays, violet otherwise.
    /// Worked out once per cover, not on every redraw.
    var timerRing: Color {
        guard isMusicActive, let render = coverRender, !render.clusters.isEmpty else { return NitTheme.orchid }
        let key = render.source
        if let cached = TimerRingCache.colour, TimerRingCache.key == key { return cached }
        let colour = Color(nsColor: CoverPalette.contrast(for: render.clusters))
        TimerRingCache.key = key
        TimerRingCache.colour = colour
        return colour
    }
}

@MainActor
private enum TimerRingCache {
    static var key: ObjectIdentifier?
    static var colour: Color?
}
