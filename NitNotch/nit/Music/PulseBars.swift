//
//  PulseBars.swift
//  NitNotch
//
//  Five strokes that pulse while music plays. The beat is simulated: no
//  audio-analysis source is available for other apps' playback.
//

import SwiftUI

struct PulseBars: View {
    let isPlaying: Bool
    var colors: [Color] = [NitTheme.ember, NitTheme.coral, NitTheme.orchid]
    var barCount: Int = 5
    @ObservedObject private var runtime = NitRuntime.shared

    var body: some View {
        // Still while paused or the displays sleep: no reason to redraw a resting bar
        TimelineView(.animation(minimumInterval: NitTheme.glyphFrameInterval,
                                paused: !isPlaying || runtime.isDisplayAsleep
                                        || !NitMotion.allowsAmbientMotion)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                let spacing = geo.size.width * 0.12
                let barWidth = (geo.size.width - spacing * CGFloat(barCount - 1)) / CGFloat(barCount)
                HStack(alignment: .center, spacing: spacing) {
                    ForEach(0..<barCount, id: \.self) { i in
                        Capsule()
                            .frame(width: barWidth, height: geo.size.height * level(bar: i, time: t))
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .foregroundStyle(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
            }
        }
        .animation(.easeOut(duration: 0.3), value: isPlaying)
    }

    /// Stepped (12 fps) per-bar levels from incommensurate sines, so no two frames repeat.
    private func level(bar i: Int, time t: Double) -> CGFloat {
        guard isPlaying else { return 0.22 }
        let x = Double(i)
        let beat = pow(max(0, sin(t * NitTheme.auraBeatsPerMinute / 60 * .pi)), 4)
        let wobble = 0.5 + 0.5 * sin(t * (5.3 + x * 1.7) + x * 2.1) * cos(t * (2.9 + x * 0.8))
        return CGFloat(0.25 + 0.5 * wobble + 0.25 * beat)
    }
}
