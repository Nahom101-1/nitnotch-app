//
//  SnowGlobe.swift
//  NitNotch
//
//  The open notch as a snow globe. Snow falls in three depths: far flakes are small and
//  slow, near ones large and out of focus, and a few crystals turn as they fall. The
//  pointer pushes flakes aside. While the notch stays open, snow settles along its
//  bottom edge. Reduce Motion or Minimal holds it all still.
//

import SwiftUI

struct SnowGlobe: View {
    /// Snow gathers along the bottom edge.
    var settles = true
    @State private var openedAt = Date()

    private struct Layer {
        let count: Int
        let size: ClosedRange<Double>
        let speed: ClosedRange<Double>
        let opacity: Double
        let sway: Double
        let push: Double
        let blur: CGFloat
    }

    private static let layers = [
        Layer(count: 28, size: 0.5...0.9, speed: 5...8, opacity: 0.35, sway: 2, push: 22, blur: 0),
        Layer(count: 16, size: 0.9...1.6, speed: 9...14, opacity: 0.62, sway: 4, push: 32, blur: 0),
        Layer(count: 6, size: 2.4...3.6, speed: 17...24, opacity: 0.4, sway: 7, push: 46, blur: 1.6),
    ]

    var body: some View {
        let moving = NitMotion.allowsAmbientMotion
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moving)) { timeline in
            let time = moving ? timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600) : 40
            let open = moving ? timeline.date.timeIntervalSince(openedAt) : 30
            let pointer = SnowPointer.shared.location
            Canvas { context, size in
                for (depth, layer) in Self.layers.enumerated() {
                    for index in 0..<layer.count {
                        let seed = Double(depth * 100 + index) + 1
                        var point = Self.flake(seed: seed, layer: layer, time: time, size: size)
                        point = Self.pushed(point, from: pointer, radius: layer.push)
                        let radius = FestiveRandom.value(seed * 7.9, in: layer.size)
                        // Near flakes are out of focus: a soft edge from a gradient, which is
                        // far cheaper than blurring the layer offscreen every frame
                        let outer = radius + layer.blur
                        let disc = Path(ellipseIn: CGRect(x: point.x - outer, y: point.y - outer,
                                                          width: outer * 2, height: outer * 2))
                        let colour = NitTheme.moon.opacity(layer.opacity)
                        if layer.blur > 0 {
                            context.fill(disc, with: .radialGradient(
                                Gradient(stops: [.init(color: colour, location: 0),
                                                 .init(color: colour, location: max(radius - layer.blur, 0) / outer),
                                                 .init(color: colour.opacity(0), location: 1)]),
                                center: point, startRadius: 0, endRadius: outer))
                        } else {
                            context.fill(disc, with: .color(colour))
                        }
                    }
                }
                // A few crystals, turning as they fall
                for index in 0..<4 {
                    let seed = Double(500 + index)
                    let layer = Self.layers[1]
                    var point = Self.flake(seed: seed, layer: layer, time: time * 0.8, size: size)
                    point = Self.pushed(point, from: pointer, radius: 36)
                    Self.drawCrystal(in: context, at: point, radius: 3.2, angle: time * 0.6 + seed)
                }
                if settles { Self.drawBank(in: context, size: size, height: min(9, 2.5 + open * 0.45), time: time) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func flake(seed: Double, layer: Layer, time: Double, size: CGSize) -> CGPoint {
        let travel = size.height + 10
        let speed = FestiveRandom.value(seed * 3.1, in: layer.speed)
        let y = (FestiveRandom.unit(seed * 5.7) * travel + time * speed).truncatingRemainder(dividingBy: travel) - 5
        let x = FestiveRandom.unit(seed * 1.3) * size.width
            + sin(time * FestiveRandom.value(seed * 2.2, in: 0.4...0.9) + seed) * layer.sway
        return CGPoint(x: x, y: y)
    }

    /// Flakes near the pointer move out of its way, more the closer they are.
    private static func pushed(_ point: CGPoint, from pointer: CGPoint?, radius: Double) -> CGPoint {
        guard let pointer else { return point }
        let dx = point.x - pointer.x, dy = point.y - pointer.y
        let distance = max(1, hypot(dx, dy))
        guard distance < radius else { return point }
        let strength = (radius - distance) / radius * radius * 0.7
        return CGPoint(x: point.x + dx / distance * strength, y: point.y + dy / distance * strength)
    }

    private static func drawCrystal(in context: GraphicsContext, at point: CGPoint, radius: Double, angle: Double) {
        var crystal = Path()
        for arm in 0..<6 {
            let a = angle + Double(arm) * .pi / 3
            let tip = CGPoint(x: point.x + cos(a) * radius, y: point.y + sin(a) * radius)
            crystal.move(to: point)
            crystal.addLine(to: tip)
            // Two little branches on each arm
            let mid = CGPoint(x: point.x + cos(a) * radius * 0.6, y: point.y + sin(a) * radius * 0.6)
            for side in [-1.0, 1.0] {
                let b = a + side * 0.7
                crystal.move(to: mid)
                crystal.addLine(to: CGPoint(x: mid.x + cos(b) * radius * 0.35, y: mid.y + sin(b) * radius * 0.35))
            }
        }
        context.stroke(crystal, with: .color(NitTheme.moon.opacity(0.75)),
                       style: StrokeStyle(lineWidth: 0.6, lineCap: .round))
    }

    /// Snow settled along the bottom: soft lumps, with a few glints in it.
    private static func drawBank(in context: GraphicsContext, size: CGSize, height: Double, time: Double) {
        var bank = Path()
        let base = size.height
        bank.move(to: CGPoint(x: 0, y: base))
        let steps = 40
        for step in 0...steps {
            let x = size.width * Double(step) / Double(steps)
            let lump = sin(x * 0.045 + 1.3) * 0.28 + sin(x * 0.11) * 0.16 + 0.75
            bank.addLine(to: CGPoint(x: x, y: base - height * lump))
        }
        bank.addLine(to: CGPoint(x: size.width, y: base))
        bank.closeSubpath()
        context.fill(bank, with: .linearGradient(
            Gradient(colors: [NitTheme.moon.opacity(0.92), NitTheme.moon.opacity(0.55)]),
            startPoint: CGPoint(x: 0, y: base - height), endPoint: CGPoint(x: 0, y: base)))
        for index in 0..<7 {
            let seed = Double(900 + index)
            let x = FestiveRandom.unit(seed) * size.width
            let glint = max(0, sin(time * 2.4 + seed * 3))
            guard glint > 0.6 else { continue }
            let y = base - height * 0.55
            var star = Path()
            star.move(to: CGPoint(x: x - 1.8, y: y)); star.addLine(to: CGPoint(x: x + 1.8, y: y))
            star.move(to: CGPoint(x: x, y: y - 1.8)); star.addLine(to: CGPoint(x: x, y: y + 1.8))
            context.stroke(star, with: .color(.white.opacity((glint - 0.6) * 2.5)), lineWidth: 0.6)
        }
    }
}
