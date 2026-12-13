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

    /// nil for solid black.
    static func look(_ material: NotchMaterial, strength: Double, closed: Bool = false) -> GlassLook? {
        let s = min(max(strength, 0), 1)
        let darkening: Double
        switch material {
        case .solid: return nil
        case .smoked: darkening = 0.5 - 0.2 * s
        case .glass: darkening = 0.24 - 0.16 * s
        case .clear: darkening = 0.1 - 0.1 * s
        }
        // The closed notch holds small glyphs: always a little darker
        let shade = closed ? min(darkening + 0.3, 0.85) : darkening
        // Only Smoked uses the frosted glass; the others the clearest the system has
        return GlassLook(darkening: max(shade, 0), clearGlass: material != .smoked)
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
        // The fade lives in the same AppKit view, above the glass: AppKit views draw over
        // their SwiftUI siblings, so a SwiftUI gradient here would end up behind the glass
        GlassBackdrop(clear: look.clearGlass, tint: tint.map(NSColor.init),
                      fade: Self.fade(look, solidUntil: solidUntil))
    }

    /// The darkening from top to bottom: 1 (black) through `solidUntil`, then a curve down to
    /// the bottom edge's level, which the material and strength set.
    static func fade(_ look: GlassLook, solidUntil: CGFloat?) -> [Gradient.Stop] {
        let bottom = look.darkening * 0.15
        // A pill floats free: no black edge, just darker at the top than the bottom
        let start = solidUntil ?? 0
        // (with a little shade even on Clear: its header would vanish over a white window)
        let top = solidUntil == nil ? min(1, max(look.darkening * 1.6, 0.3)) : 1
        var stops: [Gradient.Stop] = []
        if start > 0 { stops.append(.init(color: .black.opacity(top), location: 0)) }
        for step in 0...20 {
            let u = Double(step) / 20
            // Leaves the black and arrives at the bottom level with no slope (a kink in the
            // fade shows as a line), clearing over the first 70 % of the way
            let t = min(u / 0.7, 1)
            let level = bottom + (top - bottom) * (1 - t * t * t * (t * (t * 6 - 15) + 10))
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

/// Liquid Glass on macOS 26 (it refracts and blurs what's behind the window), the frosted
/// system blur before that, with the black fade as a gradient layer on top.
private struct GlassBackdrop: NSViewRepresentable {
    let clear: Bool
    let tint: NSColor?
    let fade: [Gradient.Stop]

    final class Container: NSView {
        let glass: NSView
        let shade = CAGradientLayer()

        init() {
            if #available(macOS 26.0, *) {
                glass = NSGlassEffectView()
            } else {
                let blur = NSVisualEffectView()
                blur.material = .hudWindow
                blur.blendingMode = .behindWindow
                blur.state = .active
                blur.appearance = NSAppearance(named: .darkAqua)
                glass = blur
            }
            super.init(frame: .zero)
            wantsLayer = true
            glass.autoresizingMask = [.width, .height]
            addSubview(glass)
            let top = NSView()
            top.wantsLayer = true
            top.layer = shade
            top.autoresizingMask = [.width, .height]
            addSubview(top)
            // AppKit's y runs upwards; the fade's locations run from the top
            shade.startPoint = CGPoint(x: 0.5, y: 1)
            shade.endPoint = CGPoint(x: 0.5, y: 0)
        }

        required init?(coder: NSCoder) { nil }
    }

    func makeNSView(context: Context) -> Container { Container() }

    func updateNSView(_ view: Container, context: Context) {
        if #available(macOS 26.0, *), let glass = view.glass as? NSGlassEffectView {
            glass.style = clear ? .clear : .regular
            glass.cornerRadius = 0
            glass.tintColor = tint?.withAlphaComponent(0.2)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        view.shade.colors = fade.map { NSColor($0.color).cgColor }
        view.shade.locations = fade.map { NSNumber(value: Double($0.location)) }
        CATransaction.commit()
    }
}
