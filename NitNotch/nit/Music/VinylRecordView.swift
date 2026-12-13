//
//  VinylRecordView.swift
//  NitNotch
//
//  A record that turns at 33⅓ rpm while playing and eases to a stop on pause.
//

import SwiftUI

/// Integrates the record's angle across frames so pausing decelerates instead of snapping.
final class VinylSpin {
    private(set) var angle: Double = 0
    private var velocity: Double = 0
    private var lastDate: Date?

    /// Radians per second at 33⅓ rpm.
    private let targetVelocity = 2 * Double.pi / NitTheme.vinylSecondsPerRevolution
    /// Seconds for the platter to spin up or wind down (time constant).
    private let inertia: Double = 0.45

    func advance(to date: Date, playing: Bool) -> Double {
        defer { lastDate = date }
        guard let lastDate else { return angle }
        let dt = min(max(date.timeIntervalSince(lastDate), 0), 0.1)
        let target = playing ? targetVelocity : 0
        velocity += (target - velocity) * (1 - exp(-dt / inertia))
        angle = (angle + velocity * dt).truncatingRemainder(dividingBy: 2 * .pi)
        return angle
    }
}

struct VinylRecordView: View {
    let art: NSImage
    let isPlaying: Bool
    /// Groove count; the mini glyph record uses fewer.
    var grooves: Int = 14
    /// Vinyl colour; the player tints it toward the cover.
    var tint: Color = Color(white: 0.06)
    /// The closed-notch record is a few points wide; 30 fps is plenty there.
    var frameRate: Double = 60
    @ObservedObject private var runtime = NitRuntime.shared

    @State private var spin = VinylSpin()
    /// Keeps the timeline running while the platter winds down after a pause.
    @State private var windingDown = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / frameRate,
                                paused: (!isPlaying && !windingDown) || runtime.isDisplayAsleep
                                        || !NitMotion.allowsAmbientMotion)) { timeline in
            let angle = spin.advance(to: timeline.date, playing: isPlaying)
            // Only the rotation changes per frame; the face is drawn once and cached
            RecordFace(art: art, grooves: grooves, tint: tint)
                .equatable()
                .drawingGroup()
                .rotationEffect(.radians(angle))
        }
        .aspectRatio(1, contentMode: .fit)
        .task(id: isPlaying) {
            guard !isPlaying else { return }
            windingDown = true
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { windingDown = false }
        }
    }

}

/// The record itself, without rotation. Equatable so the 60 Hz timeline skips its body.
private struct RecordFace: View, Equatable {
    let art: NSImage
    let grooves: Int
    let tint: Color

    static func == (a: RecordFace, b: RecordFace) -> Bool {
        a.art === b.art && a.grooves == b.grooves && a.tint == b.tint
    }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                Canvas { context, canvasSize in
                    let rect = CGRect(origin: .zero, size: canvasSize)
                    context.fill(Path(ellipseIn: rect), with: .color(tint))
                    let center = CGPoint(x: rect.midX, y: rect.midY)
                    let outer = rect.width / 2
                    let inner = outer * 0.38
                    for i in 0..<grooves {
                        let r = inner + (outer - inner) * (Double(i) + 0.5) / Double(grooves)
                        let ring = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
                        context.stroke(ring, with: .color(.white.opacity(i.isMultiple(of: 3) ? 0.09 : 0.045)), lineWidth: 0.6)
                    }
                    // A sheen wedge makes the rotation readable
                    var sheen = Path()
                    sheen.move(to: center)
                    sheen.addArc(center: center, radius: outer, startAngle: .degrees(-35), endAngle: .degrees(-10), clockwise: false)
                    sheen.closeSubpath()
                    context.fill(sheen, with: .color(.white.opacity(0.05)))
                }
                Image(nsImage: art)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size * 0.36, height: size * 0.36)
                    .clipShape(Circle())
                Circle()
                    .fill(Color.black)
                    .frame(width: size * 0.04, height: size * 0.04)
            }
            .frame(width: size, height: size)
        }
    }
}
