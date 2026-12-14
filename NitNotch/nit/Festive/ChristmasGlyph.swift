//
//  ChristmasGlyph.swift
//  NitNotch
//
//  The idle closed notch in the season: a little tree in the left wing, its lights
//  blinking at the glyphs' 12 fps and its star catching the light now and then, and the
//  days to Christmas in the right. Music, alerts and timers always come first.
//  Also the present that opens when the notch wishes a merry Christmas.
//

import SwiftUI

enum ChristmasGlyph {
    struct Tree: View {
        var body: some View {
            GlyphClock { time in
                Canvas { context, size in
                    Self.draw(in: context, size: size, time: time)
                }
            }
        }

        static func draw(in context: GraphicsContext, size: CGSize, time: Double) {
            let w = size.width, h = size.height
            let cx = w / 2
            // Three tiers, widest at the bottom
            for (tier, (top, bottom, half)) in [(0.18, 0.5, 0.26), (0.33, 0.7, 0.36), (0.5, 0.88, 0.46)].enumerated() {
                var branch = Path()
                branch.move(to: CGPoint(x: cx, y: h * top))
                branch.addLine(to: CGPoint(x: cx + w * half, y: h * bottom))
                branch.addQuadCurve(to: CGPoint(x: cx - w * half, y: h * bottom), control: CGPoint(x: cx, y: h * (bottom + 0.06)))
                branch.closeSubpath()
                let shade = 0.82 + 0.06 * Double(tier)
                context.fill(branch, with: .linearGradient(
                    Gradient(colors: [NitTheme.mint.opacity(shade), NitTheme.pine]),
                    startPoint: CGPoint(x: cx, y: h * top), endPoint: CGPoint(x: cx, y: h * bottom)))
            }
            context.fill(Path(CGRect(x: cx - w * 0.06, y: h * 0.88, width: w * 0.12, height: h * 0.1)),
                         with: .color(Color(hex: 0x8A5A3B)))
            // Lights, on and off by turn
            let lights: [(Double, Double)] = [(0.42, 0.44), (0.6, 0.47), (0.36, 0.64), (0.62, 0.66), (0.47, 0.6), (0.3, 0.82), (0.55, 0.8), (0.72, 0.84)]
            let frame = Int(time * 3)
            for (index, light) in lights.enumerated() {
                let on = (frame + index * 2) % 5 != 0
                let color = NitTheme.festiveBulbs[index % NitTheme.festiveBulbs.count]
                let r = max(0.9, w * 0.045)
                context.fill(Path(ellipseIn: CGRect(x: w * light.0 - r, y: h * light.1 - r, width: r * 2, height: r * 2)),
                             with: .color(color.opacity(on ? 1 : 0.3)))
            }
            // The star, with a glint every few seconds
            let star = CGPoint(x: cx, y: h * 0.14)
            let glint = max(0, sin(time * 1.3)) > 0.93
            context.fill(starPath(at: star, radius: w * (glint ? 0.15 : 0.11)), with: .color(NitTheme.gold))
            if glint {
                var rays = Path()
                rays.move(to: CGPoint(x: star.x - w * 0.3, y: star.y)); rays.addLine(to: CGPoint(x: star.x + w * 0.3, y: star.y))
                rays.move(to: CGPoint(x: star.x, y: star.y - h * 0.16)); rays.addLine(to: CGPoint(x: star.x, y: star.y + h * 0.16))
                context.stroke(rays, with: .color(NitTheme.gold.opacity(0.7)), lineWidth: 0.6)
            }
        }

        static func starPath(at center: CGPoint, radius: Double) -> Path {
            var path = Path()
            for point in 0..<10 {
                let r = point.isMultiple(of: 2) ? radius : radius * 0.45
                let a = -Double.pi / 2 + Double(point) * .pi / 5
                let p = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
                point == 0 ? path.move(to: p) : path.addLine(to: p)
            }
            path.closeSubpath()
            return path
        }
    }

    struct Countdown: View {
        var body: some View {
            TimelineView(.periodic(from: .now, by: 60)) { timeline in
                Text(FestiveSeason.countdown(on: timeline.date).short)
                    .font(NitTheme.mono(11, medium: true))
                    .foregroundStyle(NitTheme.moon)
                    .monospacedDigit()
            }
        }
    }

    /// A present that wobbles, then its lid pops off.
    struct Present: View {
        @State private var opened = false
        @State private var wobble = false

        var body: some View {
            GeometryReader { geo in
                let s = min(geo.size.width, geo.size.height)
                ZStack {
                    RoundedRectangle(cornerRadius: s * 0.08)
                        .fill(NitTheme.coral)
                        .frame(width: s * 0.66, height: s * 0.46)
                        .overlay(Rectangle().fill(NitTheme.gold).frame(width: s * 0.1))
                        .offset(y: s * 0.18)
                    Group {
                        RoundedRectangle(cornerRadius: s * 0.06)
                            .fill(Color(hex: 0xE8455F))
                            .frame(width: s * 0.76, height: s * 0.16)
                            .overlay(Rectangle().fill(NitTheme.gold).frame(width: s * 0.1))
                        // The bow
                        HStack(spacing: 0) {
                            Ellipse().stroke(NitTheme.gold, lineWidth: 1.2).frame(width: s * 0.2, height: s * 0.13)
                            Ellipse().stroke(NitTheme.gold, lineWidth: 1.2).frame(width: s * 0.2, height: s * 0.13)
                        }
                        .offset(y: -s * 0.12)
                    }
                    .offset(x: opened ? s * 0.12 : 0, y: opened ? -s * 0.22 : -s * 0.08)
                    .rotationEffect(.degrees(opened ? -24 : 0))
                }
                .rotationEffect(.degrees(wobble ? 7 : 0))
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .onAppear {
                guard NitMotion.allowsAmbientMotion else { opened = true; return }
                withAnimation(.easeInOut(duration: 0.12).repeatCount(5, autoreverses: true)) { wobble = true }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(650))
                    wobble = false
                    withAnimation(NitMotion.open) { opened = true }
                }
            }
        }
    }
}
