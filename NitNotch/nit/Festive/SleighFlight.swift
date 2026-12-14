//
//  SleighFlight.swift
//  NitNotch
//
//  Santa's sleigh and two reindeer, drawn, arcing across the open notch past a pale moon
//  and leaving a trail of golden sparkles. It flies the first time the notch opens each
//  day, when you open the notch from the Christmas tree glyph, and from Settings.
//

import Defaults
import SwiftUI

struct SleighFlight: View {
    private static let duration: TimeInterval = 3.6
    @ObservedObject private var festive = FestiveCenter.shared
    @State private var start: Date?

    var body: some View {
        Group {
            if let start {
                TimelineView(.animation) { timeline in
                    let elapsed = timeline.date.timeIntervalSince(start)
                    Canvas { context, size in
                        Self.draw(in: context, size: size, progress: min(1, elapsed / Self.duration), time: elapsed)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            if festive.sleighPending || FestiveSeason.claimDay(.lastSleighDay) { fly() }
        }
        .onChange(of: festive.sleigh) { fly() }
    }

    private func fly() {
        festive.sleighPending = false
        guard NitMotion.allowsAmbientMotion else { return }
        let launch = Date()
        start = launch
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.duration + 0.4))
            if start == launch { start = nil }
        }
    }

    /// Right to left on a gentle arc.
    private static func position(_ progress: Double, in size: CGSize) -> CGPoint {
        CGPoint(x: size.width + 70 - (size.width + 190) * progress,
                y: size.height * 0.64 - sin(progress * .pi) * size.height * 0.36)
    }

    static func draw(in context: GraphicsContext, size: CGSize, progress: Double, time: Double) {
        // The moon rises and sets with the flight
        let presence = sin(min(1, progress * 1.15) * .pi)
        let moon = CGPoint(x: size.width * 0.7, y: size.height * 0.36)
        var halo = context
        halo.addFilter(.blur(radius: 14))
        halo.fill(Path(ellipseIn: CGRect(x: moon.x - 34, y: moon.y - 34, width: 68, height: 68)),
                  with: .color(NitTheme.moon.opacity(0.16 * presence)))
        context.fill(Path(ellipseIn: CGRect(x: moon.x - 22, y: moon.y - 22, width: 44, height: 44)),
                     with: .color(NitTheme.moon.opacity(0.22 * presence)))

        // Sparkles where the sleigh has been
        for step in 1...18 {
            let past = progress - Double(step) * 0.011
            guard past > 0 else { break }
            let point = position(past, in: size)
            let fade = 1 - Double(step) / 18
            let twinkle = 0.5 + 0.5 * sin(time * 18 + Double(step) * 1.9)
            let radius = 2.6 * fade
            let jitter = CGPoint(x: point.x + 36 + FestiveRandom.value(Double(step), in: -3...3),
                                 y: point.y + 10 + FestiveRandom.value(Double(step) * 2, in: -3...3))
            context.fill(sparkle(at: jitter, radius: radius), with: .color(NitTheme.gold.opacity(fade * twinkle)))
        }

        let point = position(progress, in: size)
        var sleigh = context
        sleigh.translateBy(x: point.x, y: point.y)
        // Nose up on the way up, down on the way down
        sleigh.rotate(by: .radians(cos(progress * .pi) * -0.12))
        drawTeam(in: sleigh, gallop: Int(time * 12) % 2 == 0)
    }

    private static func sparkle(at point: CGPoint, radius: Double) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: point.x, y: point.y - radius * 2))
        path.addQuadCurve(to: CGPoint(x: point.x + radius * 2, y: point.y), control: point)
        path.addQuadCurve(to: CGPoint(x: point.x, y: point.y + radius * 2), control: point)
        path.addQuadCurve(to: CGPoint(x: point.x - radius * 2, y: point.y), control: point)
        path.addQuadCurve(to: CGPoint(x: point.x, y: point.y - radius * 2), control: point)
        return path
    }

    /// Two reindeer leading, then the sleigh with Santa and his sack. Origin at the lead
    /// reindeer's head, facing left.
    private static func drawTeam(in context: GraphicsContext, gallop: Bool) {
        let fur = Color(hex: 0xC99A6B)
        for (index, x) in [0.0, 24].enumerated() {
            let lift = (index == 0) == gallop ? -1.0 : 1.0
            // Legs, stretched or tucked by turn
            var legs = Path()
            for (hip, reach) in [(x + 4.5, -3.5), (x + 6.5, -2.0), (x + 12.5, 2.5), (x + 14, 3.5)] {
                legs.move(to: CGPoint(x: hip, y: 12))
                legs.addLine(to: CGPoint(x: hip + reach * (gallop ? 1 : 0.35), y: 17 + lift * 0.5))
            }
            context.stroke(legs, with: .color(fur), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            context.fill(Path(ellipseIn: CGRect(x: x + 3, y: 7 + lift * 0.4, width: 13, height: 6.5)), with: .color(fur))
            var neck = Path()
            neck.move(to: CGPoint(x: x + 5, y: 9))
            neck.addLine(to: CGPoint(x: x + 1.5, y: 4))
            context.stroke(neck, with: .color(fur), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            context.fill(Path(ellipseIn: CGRect(x: x - 2, y: 1.5, width: 5.2, height: 4)), with: .color(fur))
            var antlers = Path()
            antlers.move(to: CGPoint(x: x + 1.5, y: 2)); antlers.addLine(to: CGPoint(x: x + 0.5, y: -2.5))
            antlers.move(to: CGPoint(x: x + 0.9, y: -0.5)); antlers.addLine(to: CGPoint(x: x - 1.2, y: -1.6))
            antlers.move(to: CGPoint(x: x + 2.5, y: 2)); antlers.addLine(to: CGPoint(x: x + 3.6, y: -2.2))
            context.stroke(antlers, with: .color(Color(hex: 0xE9D8BF)), style: StrokeStyle(lineWidth: 0.8, lineCap: .round))
            // The first reindeer's nose glows
            if index == 0 {
                var glow = context
                glow.addFilter(.blur(radius: 2))
                glow.fill(Path(ellipseIn: CGRect(x: x - 3.6, y: 2.2, width: 4, height: 4)), with: .color(NitTheme.coral))
                context.fill(Path(ellipseIn: CGRect(x: x - 2.8, y: 3, width: 2.2, height: 2.2)), with: .color(NitTheme.coral))
            }
        }
        // Reins from the team to the sleigh
        var reins = Path()
        reins.move(to: CGPoint(x: 15, y: 9)); reins.addLine(to: CGPoint(x: 26, y: 9))
        reins.move(to: CGPoint(x: 39, y: 9)); reins.addQuadCurve(to: CGPoint(x: 52, y: 12), control: CGPoint(x: 46, y: 13))
        context.stroke(reins, with: .color(NitTheme.gold.opacity(0.8)), lineWidth: 0.7)

        // The sleigh
        var body = Path()
        body.move(to: CGPoint(x: 50, y: 10))
        body.addQuadCurve(to: CGPoint(x: 56, y: 6), control: CGPoint(x: 49, y: 5))
        body.addLine(to: CGPoint(x: 56, y: 12))
        body.addLine(to: CGPoint(x: 76, y: 12))
        body.addQuadCurve(to: CGPoint(x: 79, y: 4), control: CGPoint(x: 80, y: 9))
        body.addLine(to: CGPoint(x: 80, y: 17))
        body.addLine(to: CGPoint(x: 54, y: 17))
        body.closeSubpath()
        // Santa and the sack sit behind the sleigh's side
        context.fill(Path(ellipseIn: CGRect(x: 69, y: 3, width: 11, height: 10)), with: .color(Color(hex: 0x8A5A3B)))
        context.fill(Path(ellipseIn: CGRect(x: 59, y: 5, width: 10, height: 10)), with: .color(NitTheme.coral))
        context.fill(Path(ellipseIn: CGRect(x: 60.5, y: 0.5, width: 6, height: 6)), with: .color(Color(hex: 0xF3C9A6)))
        context.fill(Path(ellipseIn: CGRect(x: 60, y: 3.6, width: 7, height: 4.5)), with: .color(.white))
        var hat = Path()
        hat.move(to: CGPoint(x: 60, y: 2)); hat.addLine(to: CGPoint(x: 67.5, y: 2))
        hat.addQuadCurve(to: CGPoint(x: 69, y: -3.5), control: CGPoint(x: 66, y: -4))
        hat.closeSubpath()
        context.fill(hat, with: .color(NitTheme.coral))
        context.fill(Path(ellipseIn: CGRect(x: 68, y: -4.8, width: 2.6, height: 2.6)), with: .color(.white))
        context.fill(body, with: .linearGradient(Gradient(colors: [Color(hex: 0xE8455F), Color(hex: 0xA51F38)]),
                                                 startPoint: CGPoint(x: 0, y: 4), endPoint: CGPoint(x: 0, y: 17)))
        context.stroke(body, with: .color(NitTheme.gold), lineWidth: 0.7)
        var runner = Path()
        runner.move(to: CGPoint(x: 82, y: 20))
        runner.addLine(to: CGPoint(x: 52, y: 20))
        runner.addQuadCurve(to: CGPoint(x: 50, y: 15.5), control: CGPoint(x: 47, y: 20))
        runner.move(to: CGPoint(x: 58, y: 17)); runner.addLine(to: CGPoint(x: 58, y: 20))
        runner.move(to: CGPoint(x: 76, y: 17)); runner.addLine(to: CGPoint(x: 76, y: 20))
        context.stroke(runner, with: .color(NitTheme.gold), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
    }
}
