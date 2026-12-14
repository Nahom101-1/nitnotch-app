//
//  SnowfallView.swift
//  NitNotch
//
//  A few flakes drifting down behind the open notch's content, at the glyphs' 12 fps.
//  Each flake's place is worked out from the time and its index, so nothing is stored.
//  With motion reduced they hold still.
//

import SwiftUI

struct SnowfallView: View {
    var count = 24

    var body: some View {
        let moving = NitMotion.allowsAmbientMotion
        TimelineView(.animation(minimumInterval: NitTheme.glyphFrameInterval, paused: !moving)) { timeline in
            let time = moving ? timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600) : 0
            Canvas { context, size in
                let travel = size.height + 8
                for index in 0..<count {
                    let seed = Double(index) + 1
                    let speed = 8 + 12 * Self.unit(seed * 3.1)
                    let y = (Self.unit(seed * 5.7) * travel + time * speed).truncatingRemainder(dividingBy: travel) - 4
                    let x = Self.unit(seed * 1.3) * size.width + sin(time * 0.7 + seed) * 4
                    let radius = 0.6 + 1.1 * Self.unit(seed * 7.9)
                    let flake = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                    context.fill(Path(ellipseIn: flake),
                                 with: .color(NitTheme.moon.opacity(0.3 + 0.4 * Self.unit(seed * 9.3))))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// A steady pseudo-random number in 0..<1 for a seed.
    private static func unit(_ seed: Double) -> Double {
        let value = sin(seed * 12.9898) * 43758.5453
        return value - floor(value)
    }
}
