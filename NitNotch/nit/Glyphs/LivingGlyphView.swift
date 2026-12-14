//
//  LivingGlyphView.swift
//  NitNotch
//
//  The closed notch never sits still: each activity gets a tiny hand-animated
//  glyph in the wings. Glyphs redraw at 12 fps for a stop-motion feel.
//

import Defaults
import SwiftUI

struct LivingGlyphView: View {
    let kind: GlyphKind
    @EnvironmentObject var vm: NotchViewModel

    var body: some View {
        let height = max(vm.effectiveClosedNotchHeight - 12, 14)
        let wings = Self.wingWidths(for: kind, height: height, screenUUID: vm.screenUUID)
        HStack(spacing: 8) {
            // Each wing has its own identity, so a change on one side (a track flash, a
            // lyric) leaves the other alone: the mini record keeps spinning instead of restarting
            left
                .id(leftIdentity)
                .transition(Self.wingTransition)
                .frame(width: wings.left, height: height)
            Rectangle()
                .fill(.black)
                .frame(width: vm.closedNotchSize.width - cornerRadiusInsets.closed.top)
            right
                .id(rightIdentity)
                .transition(Self.wingTransition)
                .frame(width: wings.right, height: height, alignment: .trailing)
        }
        .frame(height: vm.effectiveClosedNotchHeight, alignment: .center)
        .transition(.opacity.combined(with: .scale(scale: 0.9)))
        // VoiceOver hears one sentence for the row, not its pieces
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(GlyphAccessibility.summary(for: kind))
    }

    private static var wingTransition: AnyTransition {
        NitMotion.reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.85))
    }

    /// The spinning record is the same view whether it's alone or beside a flash or lyric.
    private var leftIdentity: String {
        switch kind {
        case .nowPlaying, .nowPlayingTitle, .trackChange: return "record"
        case .lyrics: return Defaults[.closedLyrics] == .left ? "lyrics" : "record"
        default: return "left-\(kind)"
        }
    }

    private var rightIdentity: String {
        switch kind {
        case .lyrics: return Defaults[.closedLyrics] == .left ? "record" : "lyrics"
        default: return "right-\(kind)"
        }
    }

    /// Full width of the glyph row: both wings, the notch, and the gaps between.
    static func rowWidth(for kind: GlyphKind, vm: NotchViewModel) -> CGFloat {
        let wings = wingWidths(for: kind, height: max(vm.effectiveClosedNotchHeight - 12, 14), screenUUID: vm.screenUUID)
        return wings.left + wings.right + 16 + vm.closedNotchSize.width - cornerRadiusInsets.closed.top
    }

    /// Left wing holds the glyph; the right wing is wider when it carries text.
    static func wingWidths(for kind: GlyphKind, height: CGFloat, screenUUID: String?) -> (left: CGFloat, right: CGFloat) {
        switch kind {
        case .nowPlaying: return (height, height)
        case .hud: return (height, 44)
        case .charging, .buds, .airDrop: return (height, 48)
        case .focusTimer: return (height, 40)
        case .christmas: return (height, 40)
        case .ping: return (height, 96)
        case .trackChange, .nowPlayingTitle: return (height, 150)
        case .lyrics:
            // Hugs the current line, capped by the free menu bar on that side
            let wing = ClosedLyricsModel.shared.wingWidth(screenUUID: screenUUID) ?? height
            return Defaults[.closedLyrics] == .left ? (wing, height) : (height, wing)
        case .musicFeedback: return (height, 64)
        }
    }

    @ViewBuilder
    private var left: some View {
        switch kind {
        case .nowPlaying: NowPlayingGlyph.Left()
        case .charging: ChargingGlyph.Left()
        case .focusTimer: FocusTimerGlyph.Left()
        case .buds: BudsGlyph.Left()
        case .hud(let type): HUDGlyph.Left(type: type)
        case .airDrop: AirDropGlyph.Left()
        case .ping(let status):
            if PingCenter.shared.current?.tag?.hasPrefix("festive-") == true {
                ChristmasGlyph.Present()
            } else {
                PingGlyph.Left(status: status)
            }
        case .christmas: ChristmasGlyph.Tree()
        case .trackChange, .nowPlayingTitle: NowPlayingGlyph.Left()
        case .lyrics:
            if Defaults[.closedLyrics] == .left {
                ClosedLyricsLine(alignment: .trailing)
            } else {
                NowPlayingGlyph.Left()
            }
        case .musicFeedback(let kind): MusicFeedbackGlyph.Left(kind: kind)
        }
    }

    @ViewBuilder
    private var right: some View {
        switch kind {
        case .nowPlaying: NowPlayingGlyph.Right()
        case .charging: ChargingGlyph.Right()
        case .focusTimer: FocusTimerGlyph.Right()
        case .buds: BudsGlyph.Right()
        case .hud(let type): HUDGlyph.Right(type: type)
        case .airDrop: AirDropGlyph.Right()
        case .ping: PingGlyph.Right()
        case .christmas: ChristmasGlyph.Countdown()
        case .trackChange: TrackChangeGlyph()
        case .nowPlayingTitle: NowPlayingTitleGlyph()
        case .lyrics:
            if Defaults[.closedLyrics] == .left {
                // The record moves to the right so the spinning stays visible
                NowPlayingGlyph.Left()
            } else {
                // Next to the camera, not out at the wing's far end
                ClosedLyricsLine(alignment: .leading)
            }
        case .musicFeedback(let kind): MusicFeedbackGlyph.Right(kind: kind)
        }
    }
}

/// 12 fps clock shared by the glyphs.
struct GlyphClock<Content: View>: View {
    @ViewBuilder var content: (Double) -> Content
    @ObservedObject private var runtime = NitRuntime.shared

    var body: some View {
        TimelineView(.animation(minimumInterval: NitTheme.glyphFrameInterval,
                                paused: runtime.isDisplayAsleep || !NitMotion.allowsAmbientMotion)) { timeline in
            content(timeline.date.timeIntervalSinceReferenceDate)
        }
    }
}

// MARK: - 01 Now Playing

enum NowPlayingGlyph {
    /// A thumbnail-sized record spins on the left.
    struct Left: View {
        @ObservedObject var music = MusicManager.shared
        @Environment(\.notchNamespace) private var namespace
        var body: some View {
            VinylRecordView(art: music.albumArt, isPlaying: music.isPlaying, grooves: 4)
                // The same object as the open sleeve: opening, it travels there
                .albumArtIdentity(namespace)
        }
    }

    /// The beat pulses through five strokes.
    struct Right: View {
        @ObservedObject var music = MusicManager.shared
        var body: some View {
            PulseBars(isPlaying: music.isPlaying, colors: music.coverPalette.gradient)
                .padding(.vertical, 2)
        }
    }
}

// MARK: - 02 Charging

enum ChargingGlyph {
    struct Left: View {
        var body: some View {
            Image(systemName: "bolt.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(NitTheme.mint)
        }
    }

    /// The battery is liquid: it sloshes when you plug in and the meniscus rises as it fills.
    struct Right: View {
        @ObservedObject var battery = BatteryStatusViewModel.shared
        @State private var pluggedAt = Date()

        var body: some View {
            HStack(spacing: 5) {
                Text("\(Int(battery.levelBattery))")
                    .font(NitTheme.mono(10, medium: true))
                    .foregroundStyle(NitTheme.mint)
                GlyphClock { t in
                    LiquidBattery(level: Double(battery.levelBattery) / 100,
                                  time: t,
                                  slosh: max(0, 1 - (Date().timeIntervalSince(pluggedAt) / 2.5)))
                }
                .frame(width: 22, height: 11)
            }
            .onAppear { pluggedAt = Date() }
            .onChange(of: battery.isPluggedIn) { pluggedAt = Date() }
        }
    }

    struct LiquidBattery: View {
        let level: Double
        let time: Double
        /// 1 right after plugging in, decaying to 0.
        let slosh: Double

        var body: some View {
            GeometryReader { geo in
                let body = CGRect(x: 0, y: 0, width: geo.size.width - 2.5, height: geo.size.height)
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(.white.opacity(0.5), lineWidth: 1)
                        .frame(width: body.width, height: body.height)
                    Canvas { context, size in
                        let inner = CGRect(x: 1.5, y: 1.5, width: body.width - 3, height: size.height - 3)
                        let fillWidth = inner.width * min(max(level, 0.04), 1)
                        // The liquid edge is a vertical meniscus that wobbles while sloshing
                        var path = Path()
                        path.move(to: CGPoint(x: inner.minX, y: inner.minY))
                        let steps = 8
                        for i in 0...steps {
                            let y = inner.minY + inner.height * Double(i) / Double(steps)
                            let wave = sin(time * 9 + Double(i) * 0.9) * (0.6 + 2.2 * slosh)
                            path.addLine(to: CGPoint(x: inner.minX + fillWidth + wave, y: y))
                        }
                        path.addLine(to: CGPoint(x: inner.minX, y: inner.maxY))
                        path.closeSubpath()
                        context.clip(to: Path(roundedRect: inner, cornerRadius: 1.5))
                        context.fill(path, with: .color(NitTheme.mint))
                    }
                    RoundedRectangle(cornerRadius: 1)
                        .fill(.white.opacity(0.5))
                        .frame(width: 1.5, height: body.height * 0.4)
                        .offset(x: body.width + 0.5)
                }
            }
        }
    }
}

// MARK: - 03 Focus Timer

enum FocusTimerGlyph {
    /// A ring slowly closes like a sundial.
    struct Left: View {
        @ObservedObject var focus = FocusTimerManager.shared
        var body: some View {
            // The ring moves a hair per second; ticking it at the glyph clock's 12 fps was waste
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                FocusRing(progress: focus.justFinished ? 0 : focus.progressRemaining(), lineWidth: 2)
                    .padding(1)
                    .opacity(focus.isPaused ? 0.5 : 1)
            }
        }
    }

    /// The minutes tick in mono beside it.
    struct Right: View {
        @ObservedObject var focus = FocusTimerManager.shared
        var body: some View {
            // The text changes once a second; the 12 fps glyph clock redrew it 12 times for each change
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Text(focus.justFinished ? "done" : WaveformScrubber.timeString(focus.remaining().rounded(.up)))
                    .font(NitTheme.mono(11, medium: true))
                    .foregroundStyle(focus.isPaused ? NitTheme.dim : .white)
                    .monospacedDigit()
            }
        }
    }
}

// MARK: - 04 Buds Connected

enum BudsGlyph {
    /// Two little capsules drift in, touch, and a halo ripples out once.
    struct Left: View {
        @ObservedObject var bluetooth = BluetoothAudioManager.shared
        var body: some View {
            GlyphClock { _ in
                let elapsed = Date().timeIntervalSince(bluetooth.recentConnection?.date ?? .distantPast)
                let drift = 1 - min(elapsed / 0.6, 1)
                let ripple = min(max((elapsed - 0.6) / 0.8, 0), 1)
                ZStack {
                    Circle()
                        .stroke(NitTheme.sky.opacity(0.7 * (1 - ripple)), lineWidth: 1)
                        .scaleEffect(0.6 + ripple * 0.9)
                    HStack(spacing: 1.5) {
                        Capsule().frame(width: 4.5, height: 11).offset(x: -5 * drift)
                        Capsule().frame(width: 4.5, height: 11).offset(x: 5 * drift)
                    }
                    .foregroundStyle(NitTheme.sky)
                }
            }
        }
    }

    struct Right: View {
        @ObservedObject var bluetooth = BluetoothAudioManager.shared
        var body: some View {
            Text(bluetooth.recentConnection?.name ?? "")
                .font(NitTheme.mono(9, medium: true))
                .foregroundStyle(NitTheme.sky)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}

// MARK: - 05 Volume / brightness / backlight

enum HUDGlyph {
    struct Left: View {
        let type: SneakContentType
        @ObservedObject var coordinator = NotchCoordinator.shared

        var body: some View {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
        }

        private var symbol: String {
            let value = coordinator.sneakPeek.value
            switch type {
            case .volume:
                if !coordinator.sneakPeek.icon.isEmpty { return coordinator.sneakPeek.icon }
                return value <= 0 ? "speaker.slash.fill" : value < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.2.fill"
            case .brightness: return value < 0.5 ? "sun.min.fill" : "sun.max.fill"
            case .backlight: return value > 0.5 ? "light.max" : "light.min"
            case .mic: return value > 0 ? "mic.fill" : "mic.slash.fill"
            default: return "circle"
            }
        }
    }

    /// Level is a single brushstroke that thickens as you turn it up.
    struct Right: View {
        let type: SneakContentType
        @ObservedObject var coordinator = NotchCoordinator.shared

        var body: some View {
            if type == .mic {
                Text(coordinator.sneakPeek.value > 0 ? "on" : "muted")
                    .font(NitTheme.mono(10, medium: true))
                    .foregroundStyle(NitTheme.ember)
            } else {
                GlyphClock { t in
                    Brushstroke(level: Double(coordinator.sneakPeek.value), time: t)
                        .fill(LinearGradient(colors: [NitTheme.ember.opacity(0.7), NitTheme.coral],
                                             startPoint: .leading, endPoint: .trailing))
                        .animation(.easeOut(duration: 0.15), value: coordinator.sneakPeek.value)
                }
                .frame(height: 10)
            }
        }
    }

    /// A wedge that grows longer and thicker with the level; the tip jitters per frame like ink.
    struct Brushstroke: Shape {
        var level: Double
        let time: Double

        var animatableData: Double {
            get { level }
            set { level = newValue }
        }

        func path(in rect: CGRect) -> Path {
            let length = rect.width * max(level, 0.02)
            let thickness = 1.5 + (rect.height - 1.5) * level
            let jitter = sin(time * 23) * 0.4
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY - 0.75))
            path.addQuadCurve(
                to: CGPoint(x: rect.minX + length, y: rect.maxY - thickness + jitter),
                control: CGPoint(x: rect.minX + length * 0.6, y: rect.maxY - thickness * 0.5)
            )
            path.addLine(to: CGPoint(x: rect.minX + length, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
            return path
        }
    }
}

// MARK: - 06 AirDrop

enum AirDropGlyph {
    /// A paper plane folds itself, then bobs while the send is in flight.
    struct Left: View {
        @State private var appeared = Date()
        var body: some View {
            GlyphClock { t in
                let fold = min(Date().timeIntervalSince(appeared) / 0.5, 1)
                Image(systemName: "paperplane")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(NitTheme.risoPink)
                    .scaleEffect(x: 0.3 + 0.7 * fold, y: 1)
                    .rotationEffect(.degrees((1 - fold) * -30))
                    .offset(y: sin(t * 4) * 1)
            }
            .onAppear { appeared = Date() }
        }
    }

    /// Dots trail behind it, then the item count.
    struct Right: View {
        @ObservedObject var sharing = ShareCenter.shared
        var body: some View {
            GlyphClock { t in
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle()
                            .frame(width: 3.5, height: 3.5)
                            .opacity(0.3 + 0.7 * max(0, sin(t * 5 - Double(i) * 0.8)))
                    }
                    Text("\(sharing.airDropItemCount)")
                        .font(NitTheme.mono(10, medium: true))
                }
                .foregroundStyle(NitTheme.risoPink)
            }
        }
    }
}

// MARK: - 07 Done ping

enum PingGlyph {
    /// ✓ / ✗ / • that draws itself in, in the status colour.
    struct Left: View {
        let status: Ping.Status
        @State private var drawn: CGFloat = 0

        var body: some View {
            ZStack {
                Circle().stroke(status.color.opacity(0.35), lineWidth: 1.5)
                mark
                    .trim(from: 0, to: drawn)
                    .stroke(status.color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .padding(5)
            }
            .onAppear {
                withAnimation(.easeOut(duration: 0.35).delay(0.1)) { drawn = 1 }
            }
        }

        private var mark: Path {
            Path { path in
                switch status {
                case .ok:
                    path.move(to: CGPoint(x: 0.1, y: 0.55))
                    path.addLine(to: CGPoint(x: 0.4, y: 0.85))
                    path.addLine(to: CGPoint(x: 0.92, y: 0.2))
                case .fail:
                    path.move(to: CGPoint(x: 0.15, y: 0.15))
                    path.addLine(to: CGPoint(x: 0.85, y: 0.85))
                    path.move(to: CGPoint(x: 0.85, y: 0.15))
                    path.addLine(to: CGPoint(x: 0.15, y: 0.85))
                case .info:
                    path.addEllipse(in: CGRect(x: 0.35, y: 0.35, width: 0.3, height: 0.3))
                }
            }
            .applying(CGAffineTransform(scaleX: 10, y: 10))
        }
    }

    struct Right: View {
        @ObservedObject var pings = PingCenter.shared
        var body: some View {
            if let ping = pings.current, ping.prominent {
                Text(ping.badge ?? ping.status.label)
                    .font(NitTheme.mono(10, medium: true))
                    .foregroundStyle(ping.status.color)
            } else if let ping = pings.current {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(ping.title)
                        .font(NitTheme.mono(10, medium: true))
                        .foregroundStyle(ping.status.color)
                    if let detail = ping.detail {
                        Text(detail)
                            .font(NitTheme.mono(8))
                            .foregroundStyle(NitTheme.dim)
                    }
                }
                .lineLimit(1)
                .truncationMode(.tail)
            }
        }
    }
}

// MARK: - 08 Track change

/// The new title, in serif, slides into the right wing.
struct TrackChangeGlyph: View {
    @ObservedObject var flash = TrackChangeFlash.shared

    var body: some View {
        if let track = flash.track {
            TrackTitleStack(title: track.title, artist: track.artist)
        }
    }
}

/// The title style: the current song's name stays beside the record.
struct NowPlayingTitleGlyph: View {
    @ObservedObject var music = MusicManager.shared

    var body: some View {
        TrackTitleStack(title: music.songTitle, artist: music.artistName)
    }
}

/// Serif title over mono artist; a new song slides in from the edge.
private struct TrackTitleStack: View {
    let title: String
    let artist: String
    @ObservedObject var music = MusicManager.shared

    var body: some View {
        VStack(alignment: .trailing, spacing: -1) {
            Text(title)
                .font(NitTheme.titleSerif(14))
                .foregroundStyle(music.coverPalette.primaryText)
            Text(artist)
                .font(NitTheme.mono(8))
                .foregroundStyle(music.coverPalette.secondaryText)
        }
        .lineLimit(1)
        .truncationMode(.tail)
        .id(title + "\u{1F}" + artist)
        .transition(.move(edge: .trailing).combined(with: .opacity))
    }
}

// MARK: - 09 Gesture feedback

enum MusicFeedbackGlyph {
    /// A heart that beats, or an arrow that darts in the swipe direction.
    struct Left: View {
        let kind: MusicFeedback.Kind
        @ObservedObject var music = MusicManager.shared
        @State private var appeared = false

        var body: some View {
            Image(systemName: kind.symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(music.coverPalette.accent)
                .scaleEffect(appeared ? 1 : (kind == .loved ? 1.6 : 0.6))
                .offset(x: appeared ? 0 : (kind == .next ? -8 : kind == .previous ? 8 : 0))
                .onAppear {
                    // A beat with some give, not a wobble
                    withAnimation(NitMotion.reduceMotion ? .easeOut(duration: 0.15)
                                  : .spring(response: 0.3, dampingFraction: 0.62)) { appeared = true }
                }
        }
    }

    struct Right: View {
        let kind: MusicFeedback.Kind
        @ObservedObject var music = MusicManager.shared
        var body: some View {
            Text(kind.label)
                .font(NitTheme.mono(9, medium: true))
                .foregroundStyle(music.coverPalette.primaryText)
                .lineLimit(1)
        }
    }
}

/// What each glyph means, read as one sentence.
@MainActor
enum GlyphAccessibility {
    static func summary(for kind: GlyphKind) -> String {
        let music = MusicManager.shared
        let track = [music.songTitle, music.artistName].filter { !$0.isEmpty }.joined(separator: " by ")
        switch kind {
        case .nowPlaying, .nowPlayingTitle:
            return music.isPlaying ? "Playing \(track)" : "Paused: \(track)"
        case .trackChange:
            return "Now playing \(track)"
        case .lyrics:
            return "Lyrics: \(ClosedLyricsModel.shared.line)"
        case .hud(let type):
            let value = Int((NotchCoordinator.shared.sneakPeek.value * 100).rounded())
            switch type {
            case .volume: return "Volume \(value) percent"
            case .brightness: return "Brightness \(value) percent"
            case .backlight: return "Keyboard backlight \(value) percent"
            case .mic: return value > 0 ? "Microphone on" : "Microphone muted"
            default: return ""
            }
        case .charging:
            return "Charging, \(Int(BatteryStatusViewModel.shared.levelBattery)) percent"
        case .buds:
            return "Headphones connected"
        case .airDrop:
            return "AirDrop in progress"
        case .focusTimer:
            return "Focus timer running"
        case .ping:
            return "Notification: \(PingCenter.shared.current?.title ?? "")"
        case .musicFeedback(let feedback):
            return feedback.label.capitalized
        case .christmas:
            return FestiveSeason.countdown(on: .now).title
        }
    }
}

/// The focus timer as a ring that closes around the album cover while music plays,
/// in a colour picked to stand out against that cover.
struct FocusRing: View {
    let progress: Double
    var lineWidth: CGFloat = 2
    @ObservedObject private var music = MusicManager.shared

    var body: some View {
        let ring = music.timerRing
        ZStack {
            if music.isMusicActive {
                // The small prepared copy: scaling the full cover into 20 pt cost real CPU
                Image(nsImage: music.coverRender?.thumbnail ?? music.albumArt)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .clipShape(Circle())
                    .padding(lineWidth + 1)
            }
            Circle().stroke(ring.opacity(0.25), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(ring, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(NitMotion.morph, value: ring)
    }
}
