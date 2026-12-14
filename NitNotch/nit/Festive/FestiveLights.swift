//
//  FestiveLights.swift
//  NitNotch
//
//  A string of small lights along the open notch's bottom edge, in the notch's own coral,
//  mint, ember and sky. Each bulb twinkles on its own beat; with motion reduced they
//  glow steadily.
//

import SwiftUI

struct FestiveLights: View {
    private static let colors = [NitTheme.coral, NitTheme.mint, NitTheme.ember, NitTheme.sky]

    var body: some View {
        let moving = NitMotion.allowsAmbientMotion
        TimelineView(.animation(minimumInterval: NitTheme.glyphFrameInterval, paused: !moving)) { timeline in
            let time = moving ? timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600) : 0
            Canvas { context, size in
                let count = max(6, Int(size.width / 26))
                let gap = size.width / CGFloat(count)
                let sag: CGFloat = 3

                // The wire dips a little between bulbs
                var wire = Path()
                wire.move(to: CGPoint(x: 0, y: 1))
                for index in 0..<count {
                    let end = CGPoint(x: gap * CGFloat(index + 1), y: 1)
                    wire.addQuadCurve(to: end, control: CGPoint(x: end.x - gap / 2, y: 1 + sag * 2))
                }
                context.stroke(wire, with: .color(.white.opacity(0.18)), lineWidth: 0.8)

                for index in 0..<count {
                    let color = Self.colors[index % Self.colors.count]
                    let glow = moving ? 0.55 + 0.45 * sin(time * 2.2 + Double(index) * 1.7) : 1
                    let center = CGPoint(x: gap * (CGFloat(index) + 0.5), y: 1 + sag + 3)
                    context.fill(Path(ellipseIn: CGRect(x: center.x - 4.5, y: center.y - 4, width: 9, height: 9)),
                                 with: .color(color.opacity(0.28 * glow)))
                    context.fill(Path(ellipseIn: CGRect(x: center.x - 1.6, y: center.y - 1.6, width: 3.2, height: 4.4)),
                                 with: .color(color.opacity(0.55 + 0.45 * glow)))
                    context.fill(Path(CGRect(x: center.x - 1, y: center.y - 2.6, width: 2, height: 1.4)),
                                 with: .color(.white.opacity(0.35)))
                }
            }
        }
        .frame(height: 12)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
