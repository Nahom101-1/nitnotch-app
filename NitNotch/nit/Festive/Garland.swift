//
//  Garland.swift
//  NitNotch
//
//  A string of glass bulbs hanging under the closed notch in two swags that sway a
//  little. Each bulb has a lit core, a highlight and a soft bloom. Idle, they twinkle;
//  when the notch has something to tell you they chase; while music plays they pulse
//  with the pulse bars, in the album's colours. Click-through.
//

import SwiftUI

struct Garland: View {
    enum Mood: Equatable { case idle, chase, music }

    var mood: Mood = .idle
    var colors: [Color] = NitTheme.festiveBulbs
    static let height: CGFloat = 18
    @ObservedObject private var runtime = NitRuntime.shared

    var body: some View {
        let moving = NitMotion.allowsAmbientMotion
        TimelineView(.animation(minimumInterval: NitTheme.glyphFrameInterval,
                                paused: !moving || runtime.isDisplayAsleep)) { timeline in
            let time = moving ? timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600) : 0
            Canvas { context, size in
                let bulbs = Self.bulbs(in: size, time: time)
                context.stroke(Self.wire(in: size, time: time), with: .color(Color(white: 0.16)), lineWidth: 0.9)

                // The bloom as a radial gradient: a blur filter would render the whole
                // canvas offscreen on every frame
                for (index, bulb) in bulbs.enumerated() {
                    let color = colors[index % max(colors.count, 1)]
                    let glow = brightness(index: index, time: time)
                    let centre = CGPoint(x: bulb.x, y: bulb.y + 2.5)
                    context.fill(Path(ellipseIn: CGRect(x: centre.x - 7, y: centre.y - 7, width: 14, height: 14)),
                                 with: .radialGradient(Gradient(colors: [color.opacity(0.6 * glow), color.opacity(0)]),
                                                       center: centre, startRadius: 0, endRadius: 7))
                }
                for (index, bulb) in bulbs.enumerated() {
                    let color = colors[index % max(colors.count, 1)]
                    let glow = brightness(index: index, time: time)
                    // The cap, then the glass hanging from it
                    context.fill(Path(roundedRect: CGRect(x: bulb.x - 1.2, y: bulb.y - 1.6, width: 2.4, height: 1.8),
                                      cornerRadius: 0.4), with: .color(Color(white: 0.32)))
                    let glass = Path(ellipseIn: CGRect(x: bulb.x - 1.9, y: bulb.y, width: 3.8, height: 5.2))
                    context.fill(glass, with: .color(color.opacity(0.45 + 0.55 * glow)))
                    context.fill(Path(ellipseIn: CGRect(x: bulb.x - 1.1, y: bulb.y + 0.8, width: 1.1, height: 1.6)),
                                 with: .color(.white.opacity(0.35 + 0.45 * glow)))
                }
            }
        }
        .frame(height: Self.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func brightness(index: Int, time: Double) -> Double {
        switch mood {
        case .idle:
            return 0.55 + 0.45 * sin(time * 1.4 + Double(index) * 2.3)
        case .chase:
            let lit = Int(time * 8) % 3 == index % 3
            return lit ? 1 : 0.2
        case .music:
            return PulseBars.level(bar: index % 5, time: time)
        }
    }

    /// Two swags from the notch's corners and its middle; the sag breathes a little.
    private static func swags(in size: CGSize, time: Double) -> [(start: CGPoint, control: CGPoint, end: CGPoint)] {
        let sag = 7 + sin(time * 0.9) * 0.8
        let anchors = [CGPoint(x: 2, y: 1), CGPoint(x: size.width / 2, y: 1), CGPoint(x: size.width - 2, y: 1)]
        return zip(anchors, anchors.dropFirst()).map { start, end in
            // A quadratic's control at twice the sag puts the lowest point at the sag
            (start, CGPoint(x: (start.x + end.x) / 2, y: 1 + sag * 2), end)
        }
    }

    private static func wire(in size: CGSize, time: Double) -> Path {
        var path = Path()
        for swag in swags(in: size, time: time) {
            path.move(to: swag.start)
            path.addQuadCurve(to: swag.end, control: swag.control)
        }
        return path
    }

    private static func bulbs(in size: CGSize, time: Double) -> [CGPoint] {
        let perSwag = max(3, min(6, Int(size.width / 70)))
        return swags(in: size, time: time).flatMap { swag in
            (0..<perSwag).map { index in
                let u = (Double(index) + 0.75) / (Double(perSwag) + 0.5)
                let a = (1 - u) * (1 - u), b = 2 * (1 - u) * u, c = u * u
                return CGPoint(x: a * swag.start.x + b * swag.control.x + c * swag.end.x,
                               y: a * swag.start.y + b * swag.control.y + c * swag.end.y)
            }
        }
    }
}
