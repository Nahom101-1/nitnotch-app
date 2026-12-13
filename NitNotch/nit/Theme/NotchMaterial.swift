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
        return GlassLook(darkening: max(shade, minimumDarkening), clearGlass: material == .clear)
    }

    /// The look from settings.
    static var current: GlassLook? { look(Defaults[.notchMaterial], strength: Defaults[.glassStrength]) }
}

/// The glass behind the notch's contents: the system glass, the darkening, and (on a screen
/// with a real notch) a black band level with the camera that fades into the glass.
struct NotchGlass: View {
    let look: GlassLook
    var tint: Color?
    /// Fractions of the height: solid black down to `blackUntil`, glass from `clearFrom`.
    var band: (blackUntil: CGFloat, clearFrom: CGFloat)?

    var body: some View {
        ZStack {
            GlassBackdrop(clear: look.clearGlass, tint: tint.map(NSColor.init))
            Color.black.opacity(look.darkening)
            if let band {
                LinearGradient(stops: [.init(color: .black, location: 0),
                                       .init(color: .black, location: band.blackUntil),
                                       .init(color: .clear, location: max(band.clearFrom, band.blackUntil + 0.01))],
                               startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

/// The light catching the glass's edge: brighter at the top left, fading round the shape.
struct GlassRim<S: Shape>: View {
    let shape: S

    var body: some View {
        shape
            .stroke(LinearGradient(colors: [.white.opacity(0.32), .white.opacity(0.06), .white.opacity(0.14)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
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
            glass.tintColor = tint?.withAlphaComponent(0.35)
        }
    }
}
