//
//  SleighFlyby.swift
//  NitNotch
//
//  Santa and his reindeer cross the open notch once a day, the first time it opens.
//  Not at all with motion reduced.
//

import Defaults
import SwiftUI

struct SleighFlyby: View {
    private static let duration: TimeInterval = 2.6
    @State private var start: Date?

    var body: some View {
        GeometryReader { geo in
            if let start {
                TimelineView(.animation) { timeline in
                    let progress = min(1, timeline.date.timeIntervalSince(start) / Self.duration)
                    Text("🦌🦌🛷🎅")
                        .font(.system(size: 13))
                        .fixedSize()
                        // Right to left, the reindeer leading, with a gentle bob
                        .position(x: geo.size.width + 50 - (geo.size.width + 100) * progress,
                                  y: geo.size.height * 0.42 + sin(progress * .pi * 4) * 3)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard NitMotion.allowsAmbientMotion, FestiveSeason.claimDay(.lastSleighDay) else { return }
            start = .now
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(Self.duration + 0.2))
                start = nil
            }
        }
    }
}
