//
//  Confetti.swift
//  NitNotch
//
//  A burst of confetti from under the notch, in the notch's colours, when the present
//  opens. Each piece's path is worked out from the time since the burst.
//

import SwiftUI

struct Confetti: View {
    @ObservedObject private var festive = FestiveCenter.shared
    @State private var start: Date?
    private static let duration: TimeInterval = 2.2

    var body: some View {
        Group {
            if let start {
                TimelineView(.animation) { timeline in
                    let elapsed = timeline.date.timeIntervalSince(start)
                    Canvas { context, size in
                        guard elapsed < Self.duration else { return }
                        Self.draw(in: context, size: size, time: elapsed)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: festive.confetti) { _, burst in
            guard let burst, NitMotion.allowsAmbientMotion else { return }
            start = burst
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(Self.duration + 0.1))
                if start == burst { start = nil }
            }
        }
    }

    private static func draw(in context: GraphicsContext, size: CGSize, time: Double) {
        let origin = CGPoint(x: size.width / 2, y: 2)
        let fade = max(0, min(1, (duration - time) / 0.6))
        for index in 0..<70 {
            let seed = Double(index) + 1
            // Out and down from the notch, then falling
            let angle = FestiveRandom.value(seed * 1.7, in: 0.12...(Double.pi - 0.12))
            let speed = FestiveRandom.value(seed * 2.9, in: 70...190)
            let drag = 1 - min(0.6, time * 0.35)
            let x = origin.x + cos(angle) * speed * time * drag
            let y = origin.y + sin(angle) * speed * 0.55 * time * drag + 90 * time * time
            guard y < size.height + 6 else { continue }
            let color = NitTheme.festiveBulbs[index % NitTheme.festiveBulbs.count]
            var piece = context
            piece.translateBy(x: x, y: y)
            piece.rotate(by: .radians(time * FestiveRandom.value(seed * 4.1, in: 4...11) + seed))
            // Flutter: the piece turns edge-on and back
            let flutter = abs(cos(time * 9 + seed))
            let rect = CGRect(x: -2.2, y: -1.2 * flutter, width: 4.4, height: max(0.4, 2.4 * flutter))
            piece.fill(index.isMultiple(of: 4) ? Path(ellipseIn: rect) : Path(rect), with: .color(color.opacity(fade)))
        }
    }
}
