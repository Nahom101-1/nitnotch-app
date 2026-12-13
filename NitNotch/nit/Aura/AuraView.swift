//
//  AuraView.swift
//  NitNotch
//
//  The glow is the album art, bleeding through the bezel. It samples the three
//  dominant cover colours and pulses on a simulated beat (≤ 6% opacity swing).
//

import Defaults
import SwiftUI

struct AuraView: View {
    @EnvironmentObject var vm: NotchViewModel
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var coordinator = NotchCoordinator.shared
    @ObservedObject var glyphSources = GlyphSources.shared
    @Default(.albumAura) private var albumAura
    @ObservedObject private var runtime = NitRuntime.shared

    var body: some View {
        let style = currentStyle
        GeometryReader { geo in
            if let style {
                // Drawn once; the beat is a Core Animation opacity pulse on its layer, which the
                // render server runs without waking NitNotch (redrawing at 15 fps cost ~7% CPU)
                LayerPulse(pulsing: style.pulses && !runtime.isDisplayAsleep && NitMotion.allowsAmbientMotion,
                           low: style.opacity / (style.opacity + NitTheme.auraPulseAmount),
                           period: 60 / NitTheme.auraBeatsPerMinute) {
                    bloom(style, in: geo.size, opacity: min(style.opacity + NitTheme.auraPulseAmount, 1))
                }
                .transition(.opacity)
            }
        }
        .animation(NitTheme.openSpring, value: style)
        .allowsHitTesting(false)
    }

    // MARK: - What to glow

    struct Style: Equatable {
        var colors: [Color]
        /// Glow radius relative to the notch width.
        var spread: CGFloat
        var opacity: Double
        var pulses: Bool
    }

    private var currentStyle: Style? {
        guard albumAura, !vm.hideOnClosed else { return nil }
        if let glyph = GlyphResolver.current(vm: vm), glyph != .nowPlaying, glyph != .nowPlayingTitle, glyph != .trackChange, vm.notchState == .closed {
            return Style(colors: [glyph.haloColor, glyph.haloColor.opacity(0.6)], spread: 0.9, opacity: 0.55, pulses: false)
        }
        let musicActive = musicManager.isPlaying || !musicManager.isPlayerIdle
        guard musicActive else { return nil }
        let colors = musicManager.auraColors.map(Color.init(nsColor:))
        if vm.notchState == .open {
            // Only the Now Playing tab blooms; shelf and calendar stay calm
            guard coordinator.currentView == .home else { return nil }
            return Style(colors: colors, spread: 1.0, opacity: musicManager.isPlaying ? 0.75 : 0.35, pulses: musicManager.isPlaying)
        }
        guard coordinator.musicLiveActivityEnabled, Defaults[.closedNowPlaying] != .nothing else { return nil }
        return Style(colors: colors, spread: 0.9, opacity: musicManager.isPlaying ? 0.5 : 0.2, pulses: musicManager.isPlaying)
    }

    // MARK: - Drawing

    private func bloom(_ style: Style, in size: CGSize, opacity: Double) -> some View {
        let notchWidth = max(vm.notchSize.width, 180)
        let notchBottom = vm.notchSize.height
        let c0 = style.colors[safe: 0] ?? NitTheme.coral
        let c1 = style.colors[safe: 1] ?? c0
        let c2 = style.colors[safe: 2] ?? c1

        // Every glow must fade to zero inside the window, or its edge shows as a hard line
        let centerY = notchBottom * 0.75
        let maxHeight = 2 * (size.height - centerY) - 8
        let mainWidth = min(notchWidth * 1.35 * style.spread, size.width - 8)
        let mainHeight = min(mainWidth * 0.5, maxHeight)
        let lobeWidth = mainWidth * 0.55
        let lobeHeight = min(lobeWidth * 0.6, maxHeight)
        let lobeOffset = min(notchWidth * 0.3, (size.width - lobeWidth) / 2 - 4)

        return ZStack {
            // Main glow centred under the notch, plus two offset lobes for colour variety
            glow(c0, width: mainWidth, height: mainHeight, at: CGPoint(x: size.width / 2, y: centerY))
            glow(c1, width: lobeWidth, height: lobeHeight, at: CGPoint(x: size.width / 2 - lobeOffset, y: centerY * 0.8))
            glow(c2, width: lobeWidth, height: lobeHeight, at: CGPoint(x: size.width / 2 + lobeOffset, y: centerY * 0.8))
        }
        .opacity(opacity)
        .frame(width: size.width, height: size.height)
    }

    private func glow(_ color: Color, width: CGFloat, height: CGFloat, at center: CGPoint) -> some View {
        Rectangle()
            .fill(EllipticalGradient(
                colors: [color.opacity(0.4), color.opacity(0.12), color.opacity(0)],
                center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5
            ))
            .frame(width: width, height: height)
            .position(center)
    }
}

/// Hosts SwiftUI content in a layer whose opacity Core Animation pulses between `low` and 1.
/// The animation runs in the render server: no redraws, no main-thread work per frame.
private struct LayerPulse<Content: View>: NSViewRepresentable {
    let pulsing: Bool
    let low: Double
    let period: Double
    @ViewBuilder let content: () -> Content

    func makeNSView(context: Context) -> NSHostingView<Content> {
        let view = NSHostingView(rootView: content())
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSHostingView<Content>, context: Context) {
        view.rootView = content()
        guard let layer = view.layer else { return }
        let key = "nitnotch.pulse"
        if pulsing {
            guard layer.animation(forKey: key) == nil else { return }
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = low
            pulse.toValue = 1
            pulse.duration = period / 2
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(pulse, forKey: key)
        } else {
            layer.removeAnimation(forKey: key)
        }
    }
}

