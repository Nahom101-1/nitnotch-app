//
//  NotchMaterial.swift
//  NitNotch
//
//  What the notch is made of: solid black, or Liquid Glass that shows what's behind it,
//  from smoked to nearly clear. Glass is the system's own material, composited by the
//  window server, so it costs NitNotch nothing per frame.
//

import AppKit
import Defaults
import SwiftUI

enum NotchMaterial: String, CaseIterable, Identifiable, Defaults.Serializable {
    case solid, smoked, glass, clear

    var id: String { rawValue }

    var label: String {
        switch self {
        case .solid: "Solid"
        case .smoked: "Smoked"
        case .glass: "Glass"
        case .clear: "Clear"
        }
    }
}

extension Defaults.Keys {
    static let notchMaterial = Key<NotchMaterial>("notchMaterial", default: .glass)
    /// 0…1 within the chosen material: higher shows more of what's behind.
    static let glassStrength = Key<Double>("glassStrength", default: 0.5)
    /// The album's colour tints the glass while music plays.
    static let glassTint = Key<Bool>("glassTint", default: true)
}

/// How a glass notch is drawn.
struct GlassLook: Equatable {
    /// Black laid over the glass so text reads on any wallpaper.
    var darkening: Double
    /// The clearest system glass rather than the regular one.
    var clearGlass: Bool

    /// Never lighter than this: white text must stay readable over a white window.
    static let minimumDarkening = 0.12

    /// nil for solid black.
    static func look(_ material: NotchMaterial, strength: Double, closed: Bool = false) -> GlassLook? {
        let s = min(max(strength, 0), 1)
        let darkening: Double
        switch material {
        case .solid: return nil
        case .smoked: darkening = 0.66 - 0.16 * s
        case .glass: darkening = 0.44 - 0.16 * s
        case .clear: darkening = 0.26 - 0.14 * s
        }
        // The closed notch holds small glyphs: always a little darker
        let shade = closed ? min(darkening + 0.22, 0.85) : darkening
        // Only Smoked uses the frosted glass; the others the clearest the system has
        return GlassLook(darkening: max(shade, minimumDarkening), clearGlass: material != .smoked)
    }

    /// The look from settings.
    static var current: GlassLook? { look(Defaults[.notchMaterial], strength: Defaults[.glassStrength]) }
}

/// The glass behind the notch's contents, as one vertical fade: solid black where the
/// notch meets the top of the screen (pixels off, like the camera housing), then easing
/// off until the bottom edge is almost clear.
struct NotchGlass: View {
    let look: GlassLook
    var tint: Color?
    /// The fraction of the height that's solid black before the fade starts (0: the fade
    /// starts right at the screen edge). nil for a floating pill, which doesn't touch the edge.
    var solidUntil: CGFloat?

    var body: some View {
        ZStack {
            GlassBackdrop(clear: look.clearGlass, tint: tint.map(NSColor.init))
            LinearGradient(stops: Self.fade(look, solidUntil: solidUntil), startPoint: .top, endPoint: .bottom)
        }
    }

    /// The darkening from top to bottom: 1 (black) through `solidUntil`, then a curve down to
    /// the bottom edge's level, which the material and strength set.
    static func fade(_ look: GlassLook, solidUntil: CGFloat?) -> [Gradient.Stop] {
        let bottom = max(0.02, look.darkening * 0.2)
        // A pill floats free: no black edge, just darker at the top than the bottom
        let start = solidUntil ?? 0
        let top = solidUntil == nil ? min(1, look.darkening * 1.6) : 1
        var stops: [Gradient.Stop] = []
        if start > 0 { stops.append(.init(color: .black.opacity(top), location: 0)) }
        for step in 0...8 {
            let u = Double(step) / 8
            // Clears quickly under the black band, then lingers nearly clear to the bottom
            let level = bottom + (top - bottom) * pow(1 - u, 2.6)
            stops.append(.init(color: .black.opacity(level), location: start + (1 - start) * Double(u)))
        }
        return stops
    }
}

/// The light catching the glass's lower edge; nothing along the black top.
struct GlassRim<S: Shape>: View {
    let shape: S

    var body: some View {
        shape
            .stroke(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.35),
                                           .init(color: .white.opacity(0.1), location: 0.7),
                                           .init(color: .white.opacity(0.3), location: 1)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 1)
            .allowsHitTesting(false)
    }
}

/// Liquid Glass on macOS 26 (it refracts and blurs what's behind the window); the frosted
/// system blur before that.
private struct GlassBackdrop: NSViewRepresentable {
    let clear: Bool
    let tint: NSColor?

    func makeNSView(context: Context) -> NSView {
        if #available(macOS 26.0, *) {
            return NSGlassEffectView()
        }
        let blur = NSVisualEffectView()
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.appearance = NSAppearance(named: .darkAqua)
        return blur
    }

    func updateNSView(_ view: NSView, context: Context) {
        if #available(macOS 26.0, *), let glass = view as? NSGlassEffectView {
            glass.style = clear ? .clear : .regular
            glass.cornerRadius = 0
            glass.tintColor = tint?.withAlphaComponent(0.2)
        }
    }
}
