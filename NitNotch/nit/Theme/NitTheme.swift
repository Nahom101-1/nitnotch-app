//
//  NitTheme.swift
//  NitNotch
//
//  Design tokens from the "Artistic Concepts" set: palette, type and motion.
//

import AppKit
import CoreText
import SwiftUI

enum NitTheme {
    // MARK: - Palette

    static let ink = Color(hex: 0x0B0A0F)
    static let notch = Color(hex: 0x000000)
    static let ember = Color(hex: 0xFF7A45)
    static let coral = Color(hex: 0xFF4F7B)
    static let orchid = Color(hex: 0x9B6BFF)
    static let moon = Color(hex: 0xF5E9DA)
    static let risoPink = Color(hex: 0xFF48B0)
    static let risoBlue = Color(hex: 0x0078BF)
    static let paper = Color(hex: 0xF2EBDD)
    static let mint = Color(hex: 0x5FD38D)
    static let sky = Color(hex: 0x6FA8FF)

    /// Aura colours used until album art provides its own.
    static let defaultAura: [NSColor] = [
        NSColor(NitTheme.coral), NSColor(NitTheme.orchid), NSColor(NitTheme.ember),
    ]

    /// Muted text on the black notch.
    static let dim = Color.white.opacity(0.45)

    // MARK: - Layout

    /// The only spacings used in the notch: 4, 8, 12, 16, 24.
    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
    }

    enum Radius {
        /// Chips, capsules' inner art, small controls.
        static let small: CGFloat = 6
        /// Cards and artwork.
        static let medium: CGFloat = 10
        /// Popovers and large surfaces.
        static let large: CGFloat = 16
    }

    /// The type scale: serif for names, mono for data, system for everything else.
    enum Size {
        static let title: CGFloat = 23
        static let heading: CGFloat = 17
        static let body: CGFloat = 13
        static let data: CGFloat = 11
        static let caption: CGFloat = 10
    }

    // MARK: - Motion

    /// The default spring for NitNotch UI; see `NitMotion` for the full set.
    static var openSpring: Animation { NitMotion.open }
    /// Live-activity glyphs redraw at 12 fps for a stop-motion feel.
    static let glyphFrameInterval: TimeInterval = 1.0 / 12.0
    /// Seconds per revolution at 33⅓ rpm.
    static let vinylSecondsPerRevolution: Double = 60.0 / (100.0 / 3.0)
    /// Aura opacity swing on the simulated beat.
    static let auraPulseAmount: Double = 0.06
    static let auraBeatsPerMinute: Double = 120

    // MARK: - Type

    private static let serifItalicName = "InstrumentSerif-Italic"
    private static let serifName = "InstrumentSerif-Regular"
    private static let monoName = "DMMono-Regular"
    private static let monoMediumName = "DMMono-Medium"
    private static let risoName = "BricolageGrotesque-96ptExtraBold_ExtraBold"

    /// Instrument Serif Italic: titles.
    static func titleSerif(_ size: CGFloat) -> Font { .custom(serifItalicName, fixedSize: size) }
    /// Instrument Serif upright.
    static func serif(_ size: CGFloat) -> Font { .custom(serifName, fixedSize: size) }
    /// DM Mono: time and meta.
    static func mono(_ size: CGFloat, medium: Bool = false) -> Font {
        .custom(medium ? monoMediumName : monoName, fixedSize: size)
    }
    /// Bricolage Grotesque: riso direction.
    static func riso(_ size: CGFloat) -> Font { .custom(risoName, fixedSize: size) }

    /// Registers the bundled fonts for this process. Call once at launch.
    static func registerFonts() {
        let urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        for url in urls {
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
                print("NitTheme: failed to register \(url.lastPathComponent): \(String(describing: error?.takeRetainedValue()))")
            }
        }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

extension View {
    /// Wide-tracked mono label, e.g. "NOW SPINNING".
    func nitLabel(_ color: Color = NitTheme.dim, size: CGFloat = 9) -> some View {
        self.font(NitTheme.mono(size, medium: true))
            .tracking(size * 0.22)
            .textCase(.uppercase)
            .foregroundStyle(color)
    }
}

// MARK: - Liquid Glass

enum NitGlass {
    /// Draw glass as flat translucent shapes. Offscreen renders (the website's pictures) can't
    /// draw Liquid Glass, so they switch this on.
    @MainActor static var flat = false
}

/// Light catching a glass control's top edge, fading round its sides.
let nitGlassEdge = LinearGradient(
    stops: [.init(color: .white.opacity(0.45), location: 0), .init(color: .white.opacity(0.08), location: 0.45),
            .init(color: .white.opacity(0.04), location: 0.7), .init(color: .white.opacity(0.18), location: 1)],
    startPoint: .top, endPoint: .bottom)

extension View {
    /// Liquid Glass on macOS 26 and later; `fallback` painted flat before that. A light
    /// edge on top: over the notch's black band the glass has nothing to refract, and the
    /// edge is what still says "glass" there.
    @ViewBuilder
    func nitGlass<S: Shape>(in shape: S, tint: Color? = nil, fallback: Color = .clear) -> some View {
        if NitGlass.flat {
            background(shape.fill(tint?.opacity(0.6) ?? (fallback == .clear ? Color.white.opacity(0.13) : fallback)))
        } else if #available(macOS 26.0, *) {
            glassEffect(.regular.tint(tint).interactive(), in: shape)
                .overlay(shape.stroke(nitGlassEdge, lineWidth: 0.8).allowsHitTesting(false))
        } else {
            background(shape.fill(fallback))
        }
    }

    /// Melts this glass into the other shapes sharing `id` (no-op before macOS 26).
    @ViewBuilder
    func nitGlassUnion(id: Int, in namespace: Namespace.ID) -> some View {
        if NitGlass.flat {
            self
        } else if #available(macOS 26.0, *) {
            glassEffectUnion(id: id, namespace: namespace)
        } else {
            self
        }
    }
}

/// Lets neighbouring glass shapes blend and morph into each other (macOS 26 and later).
struct NitGlassGroup<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: Content

    var body: some View {
        if NitGlass.flat {
            content
        } else if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}
