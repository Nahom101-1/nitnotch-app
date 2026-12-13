//
//  WaveformScrubber.swift
//  NitNotch
//
//  Scrub along a hand-drawn waveform. MediaRemote exposes no audio samples, so the
//  squiggle is procedural, seeded by the track so each song keeps its own shape.
//

import AppKit
import SwiftUI

struct WaveformShape: Shape {
    let seed: UInt64

    func path(in rect: CGRect) -> Path {
        var rng = SplitMix64(seed: seed)
        // A few layered sines with per-track phase and frequency read as hand-drawn
        let waves: [(amp: Double, freq: Double, phase: Double)] = (0..<3).map { i in
            (amp: 0.18 + rng.unit() * 0.22 / Double(i + 1),
             freq: 5 + rng.unit() * 6 * Double(i + 1),
             phase: rng.unit() * .pi * 2)
        }
        let steps = max(Int(rect.width / 2), 2)
        var path = Path()
        for step in 0...steps {
            let t = Double(step) / Double(steps)
            var y = 0.0
            for wave in waves { y += wave.amp * sin(t * wave.freq * .pi + wave.phase) }
            // Taper the ends so the line starts and finishes on the centre
            let taper = sin(t * .pi).squareRoot()
            let point = CGPoint(x: rect.minX + t * rect.width, y: rect.midY - y * taper * rect.height / 2)
            step == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        return path
    }
}

/// Deterministic generator so a track always draws the same waveform.
struct SplitMix64 {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}

struct WaveformScrubber: View {
    @ObservedObject var musicManager = MusicManager.shared
    @State private var dragProgress: Double?
    @State private var lastSeek: Date = .distantPast
    @State private var scrollMonitor: Any?

    private var seed: UInt64 {
        // FNV-1a over title + artist; String.hashValue is randomized per launch
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in (musicManager.songTitle + musicManager.artistName).utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x100_0000_01B3
        }
        return hash
    }

    var body: some View {
        // The playhead moves under 2 pt a second on a typical song and the clock once a second:
        // twice a second looks the same as 10 fps at a fifth of the redraws (dragging redraws directly)
        TimelineView(.animation(minimumInterval: 0.5, paused: !musicManager.isPlaying)) { timeline in
            let duration = max(musicManager.songDuration, 0)
            let position = musicManager.estimatedPlaybackPosition(at: timeline.date)
            let progress = dragProgress ?? (duration > 0 ? position / duration : 0)
            let shown = dragProgress.map { $0 * duration } ?? position

            VStack(spacing: 4) {
                wave(progress: min(max(progress, 0), 1))
                    .frame(height: 22)
                HStack {
                    Text(Self.timeString(shown))
                    Spacer()
                    Text("-" + Self.timeString(max(duration - shown, 0)))
                }
                .font(NitTheme.mono(10))
                .foregroundStyle(musicManager.coverPalette.secondaryText)
            }
        }
    }

    private func wave(progress: Double) -> some View {
        GeometryReader { geo in
            let width = geo.size.width
            let palette = musicManager.coverPalette
            ZStack(alignment: .leading) {
                WaveformShape(seed: seed)
                    .stroke(palette.surface, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                WaveformShape(seed: seed)
                    .stroke(
                        LinearGradient(colors: palette.gradient, startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
                    )
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: width * progress)
                    }
                Circle()
                    .fill(palette.primaryText)
                    .frame(width: 9, height: 9)
                    .offset(x: width * progress - 4.5)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        dragProgress = min(max(value.location.x / width, 0), 1)
                    }
                    .onEnded { value in
                        let target = min(max(value.location.x / width, 0), 1) * musicManager.songDuration
                        musicManager.seek(to: target)
                        // Hold the dragged position until the player reports the new time
                        Task {
                            try? await Task.sleep(for: .milliseconds(400))
                            dragProgress = nil
                        }
                    }
            )
            .onHover { hovering in
                hovering ? installScrollMonitor() : removeScrollMonitor()
            }
            // The notch can close under the pointer without a hover-out
            .onDisappear { removeScrollMonitor() }
        }
    }

    /// ⌥ + scroll over the waveform scrubs in 5-second steps.
    private func installScrollMonitor() {
        guard scrollMonitor == nil else { return }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard event.modifierFlags.contains(.option) else { return event }
            let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY / 10 : event.scrollingDeltaY
            guard abs(delta) > 0.1, Date().timeIntervalSince(lastSeek) > 0.08 else { return nil }
            lastSeek = Date()
            musicManager.skip(seconds: delta > 0 ? -5 : 5)
            return nil
        }
    }

    private func removeScrollMonitor() {
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        scrollMonitor = nil
    }

    static func timeString(_ seconds: Double) -> String {
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
