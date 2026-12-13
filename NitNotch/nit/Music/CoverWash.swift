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

extension Defaults.Keys {
    /// The Tray's open notch is frosted glass instead of solid black.
    static let trayGlass = Key<Bool>("trayGlass", default: true)
}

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

    @Default(.trayGlass) private var trayGlass

    /// The Tray in glass: what's behind the notch shows through, softly blurred.
    private var isGlass: Bool { trayGlass && vm.notchState == .open && coordinator.currentView == .shelf }

    /// Full strength on Now Playing; a quieter wash behind the other tabs.
    private var strength: Double { coordinator.currentView == .home ? 1 : 0.5 }

    var body: some View {
        let palette = musicManager.coverPalette
        ZStack {
            if isGlass {
                NotchGlass(blackUntil: notchBand, clearFrom: blackUntil)
                    .transition(.opacity)
            } else {
                Color.black
            }
            if isActive {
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
                .opacity(strength)
                .transition(.opacity)
            }
        }
        .clipped()
        .animation(NitTheme.openSpring, value: isActive)
        .animation(NitTheme.openSpring, value: palette)
        .animation(NitTheme.openSpring, value: strength)
        .animation(NitMotion.quick, value: isGlass)
    }
}

/// Frosted glass for the open notch: the desktop and windows behind it, blurred and darkened
/// enough to read on. The band level with the camera stays black, so the panel still grows
/// out of the hardware notch, and fades into the glass below the tabs.
struct NotchGlass: View {
    /// Fractions of the height: solid black down to here…
    let blackUntil: CGFloat
    /// …fading to nothing by here.
    let clearFrom: CGFloat

    var body: some View {
        ZStack {
            BehindWindowBlur()
            // Dark enough for white text over a bright wallpaper
            Color.black.opacity(0.38)
            LinearGradient(stops: [.init(color: .black, location: 0),
                                   .init(color: .black, location: blackUntil),
                                   .init(color: .clear, location: max(clearFrom, blackUntil + 0.01))],
                           startPoint: .top, endPoint: .bottom)
        }
    }
}

/// The system blur of whatever is behind the window (the notch's window is transparent).
private struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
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
