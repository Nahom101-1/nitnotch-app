//
//  CoverPalette.swift
//  NitNotch
//
//  The whole Now Playing page is painted from the cover: a deep wash of its
//  dominant colour, text tinted toward it, and its most vivid colour as accent.
//  Colourless covers get a monochrome player rather than a borrowed theme colour.
//

import AppKit
import SwiftUI

struct CoverPalette: Equatable {
    var background: Color
    var surface: Color
    var accent: Color
    var onAccent: Color
    var primaryText: Color
    var secondaryText: Color
    var gradient: [Color]

    static let neutral = CoverPalette(
        background: Color(white: 0.06),
        surface: Color(white: 0.16),
        accent: NitTheme.moon,
        onAccent: .black,
        primaryText: NitTheme.moon,
        secondaryText: NitTheme.moon.opacity(0.6),
        gradient: [NitTheme.moon.opacity(0.7), NitTheme.moon]
    )

    init(background: Color, surface: Color, accent: Color, onAccent: Color,
         primaryText: Color, secondaryText: Color, gradient: [Color]) {
        self.background = background
        self.surface = surface
        self.accent = accent
        self.onAccent = onAccent
        self.primaryText = primaryText
        self.secondaryText = secondaryText
        self.gradient = gradient
    }

    /// The palette for `clusters` under the user's colour mode.
    static func styled(clusters: [ColorCluster], mode: NotchColorMode) -> CoverPalette {
        switch mode {
        case .cover: CoverPalette(clusters: clusters)
        case .accent: CoverPalette(clusters: [ColorCluster(color: NSColor.effectiveAccent, weight: 1)])
        case .monochrome: .neutral
        }
    }

    init(clusters: [ColorCluster]) {
        guard let dominant = clusters.first else {
            self = .neutral
            return
        }

        // Deep wash in the hue of the biggest cluster, dark enough for the notch to blend in
        let base = dominant.color.hsb
        let backgroundNS = NSColor(hue: base.h, saturation: base.s * 0.8,
                                   brightness: min(max(base.b * 0.35, 0.10), 0.20), alpha: 1)
        let surfaceNS = NSColor(hue: base.h, saturation: base.s * 0.6,
                                brightness: min(backgroundNS.hsb.b + 0.08, 0.3), alpha: 1)

        // Most vivid cluster as accent; a colourless cover uses its lightest tone instead
        let vivid = clusters
            .filter { $0.color.hsb.s >= 0.3 && $0.color.hsb.b >= 0.15 }
            .max { $0.color.hsb.s * $0.color.hsb.b < $1.color.hsb.s * $1.color.hsb.b }
        let accentNS: NSColor
        if let vivid {
            let (h, s, b) = vivid.color.hsb
            accentNS = NSColor(hue: h, saturation: min(s * 1.05, 1), brightness: max(b, 0.75), alpha: 1)
        } else {
            let lightest = clusters.max { $0.color.hsb.b < $1.color.hsb.b }?.color ?? .white
            let (h, s, b) = lightest.hsb
            accentNS = NSColor(hue: h, saturation: min(s, 0.12), brightness: max(b, 0.85), alpha: 1)
        }
        let accentHSB = accentNS.hsb

        let onAccentNS = accentNS.relativeLuminance > 0.55
            ? NSColor(hue: accentHSB.h, saturation: min(accentHSB.s, 0.6), brightness: 0.15, alpha: 1)
            : NSColor.white

        // Near-white tinted toward the accent; nudged until it reads against the wash
        var textNS = NSColor(hue: accentHSB.h, saturation: vivid == nil ? 0.03 : 0.08, brightness: 0.96, alpha: 1)
        while Self.contrast(textNS, backgroundNS) < 4.5, textNS.hsb.s > 0.01 {
            textNS = NSColor(hue: accentHSB.h, saturation: textNS.hsb.s - 0.02, brightness: 1, alpha: 1)
        }

        let vividColors = AuraColors.from(clusters).map(Color.init(nsColor:))

        background = Color(nsColor: backgroundNS)
        surface = Color(nsColor: surfaceNS)
        accent = Color(nsColor: accentNS)
        onAccent = Color(nsColor: onAccentNS)
        primaryText = Color(nsColor: textNS)
        secondaryText = Color(nsColor: textNS).opacity(0.62)
        gradient = vividColors.isEmpty
            ? [Color(nsColor: accentNS).opacity(0.6), Color(nsColor: accentNS)]
            : Array(vividColors.prefix(3))
    }

    private static func contrast(_ a: NSColor, _ b: NSColor) -> Double {
        let (l1, l2) = (a.relativeLuminance, b.relativeLuminance)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }
}
