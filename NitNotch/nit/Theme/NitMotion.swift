//
//  NitMotion.swift
//  NitNotch
//
//  Every movement in NitNotch uses one of four springs. With Reduce Motion on (or the
//  Minimal setting), each becomes a short fade-speed ease and continuous motion (vinyl,
//  aura, pulse) stops. Subtle keeps the motion but takes the bounce out.
//

import AppKit
import Defaults
import SwiftUI

enum NitMotion {
    /// Opening: quick, with a touch of give, as if the notch breathes out.
    static var open: Animation { resolve(.spring(response: 0.38, dampingFraction: 0.82)) }
    /// Closing: a little faster and without overshoot, so it never bounces back open.
    static var close: Animation { resolve(.spring(response: 0.32, dampingFraction: 1)) }
    /// The closed notch changing width or height as activities come and go.
    static var morph: Animation { resolve(.spring(response: 0.34, dampingFraction: 0.88)) }
    /// Small controls and state flips: buttons, toggles, glyph swaps.
    static var quick: Animation { resolve(.spring(response: 0.24, dampingFraction: 0.9)) }

    /// The system Reduce Motion setting, or NitNotch's own Minimal setting.
    static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Defaults[.motionIntensity] == .minimal
    }

    /// Continuous decorative motion (spinning vinyl, aura pulse, pulse bars) runs only
    /// when motion isn't reduced.
    static var allowsAmbientMotion: Bool { !reduceMotion }

    private static func resolve(_ animation: Animation) -> Animation {
        if reduceMotion { return .easeInOut(duration: 0.15) }
        // Subtle: the same timing, settled without overshoot
        if Defaults[.motionIntensity] == .subtle { return .smooth(duration: 0.3) }
        return animation
    }

    /// The open notch's content: its layers reveal themselves in order (`notchReveal`), so
    /// arriving adds nothing; leaving, it fades with the closing shape.
    static var openContentTransition: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .identity, removal: .opacity)
    }

    /// Content appearing in the open notch: a slight lift from the top edge and a fade.
    static var contentTransition: AnyTransition {
        reduceMotion || Defaults[.motionIntensity] == .subtle
            ? .opacity
            : .asymmetric(
                insertion: .opacity.combined(with: .scale(scale: 0.96, anchor: .top)),
                removal: .opacity
            )
    }
}

// MARK: - Opening choreography

/// When each layer of the open notch arrives, after the shape starts to grow: the cover
/// travels at once (matched geometry), then the words, the controls, and the decoration.
enum NotchRevealStep: Int {
    case text = 1, controls, decoration

    var delay: Double {
        switch self {
        case .text: 0.08
        case .controls: 0.14
        case .decoration: 0.2
        }
    }
}

private struct NotchReveal: ViewModifier {
    let step: NotchRevealStep
    @State private var shown = false

    func body(content: Content) -> some View {
        let travels = !NitMotion.reduceMotion && Defaults[.motionIntensity] == .full
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || !travels ? 0 : 6)
            .onAppear {
                guard !shown else { return }
                if NitMotion.reduceMotion {
                    shown = true
                } else {
                    withAnimation(NitMotion.open.delay(step.delay)) { shown = true }
                }
            }
    }
}

extension View {
    /// Fades (and, at Full motion, lifts) this layer in at its place in the opening sequence.
    func notchReveal(_ step: NotchRevealStep) -> some View {
        modifier(NotchReveal(step: step))
    }
}

private struct NotchNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    /// Shared by the closed notch and the open one, so the cover travels between them.
    var notchNamespace: Namespace.ID? {
        get { self[NotchNamespaceKey.self] }
        set { self[NotchNamespaceKey.self] = newValue }
    }
}

extension View {
    /// Marks the view that carries the album art, closed or open, as one object.
    @ViewBuilder
    func albumArtIdentity(_ namespace: Namespace.ID?) -> some View {
        if let namespace {
            matchedGeometryEffect(id: "albumArt", in: namespace)
        } else {
            self
        }
    }
}
