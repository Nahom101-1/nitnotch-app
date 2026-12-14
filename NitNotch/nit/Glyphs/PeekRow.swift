//
//  PeekRow.swift
//  NitNotch
//
//  What the closed notch shows when you hover it: the glyph's next fact, one line, before
//  the notch opens. It answers "what is this?" without asking you to open anything.
//  The same row carries attention: an outcome (a finished timer, a failed share, a CI
//  ping) shows it without a hover, for as long as the ping lasts.
//

import SwiftUI

struct PeekRow: View {
    let kind: GlyphKind
    @ObservedObject private var music = MusicManager.shared
    @ObservedObject private var pings = PingCenter.shared

    static let height: CGFloat = 30

    /// Glyphs that have something more to say on hover.
    static func supports(_ kind: GlyphKind) -> Bool {
        switch kind {
        case .nowPlaying, .lyrics, .ping, .christmas: true
        default: false
        }
    }

    /// Glyphs whose row shows without a hover: an outcome worth a moment of attention.
    @MainActor
    static func demandsAttention(_ kind: GlyphKind) -> Bool {
        if case .ping = kind { return PingCenter.shared.current?.prominent == true }
        return false
    }

    var body: some View {
        switch kind {
        case .nowPlaying, .lyrics: nowPlaying
        case .ping: ping
        case .christmas: christmas
        default: EmptyView()
        }
    }

    @ViewBuilder
    private var ping: some View {
        if let ping = pings.current {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(ping.title)
                    .font(NitTheme.titleSerif(15))
                    .foregroundStyle(ping.status.color)
                    .layoutPriority(1)
                if let detail = ping.detail {
                    Text(detail)
                        .font(NitTheme.mono(NitTheme.Size.caption))
                        .foregroundStyle(NitTheme.dim)
                }
            }
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity)
            .frame(height: Self.height)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([ping.title, ping.detail].compactMap { $0 }.joined(separator: ", "))
        }
    }

    private var christmas: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let countdown = FestiveSeason.countdown(on: timeline.date)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(countdown.title)
                    .font(NitTheme.titleSerif(15))
                    .foregroundStyle(NitTheme.moon)
                    .layoutPriority(1)
                Text(countdown.detail)
                    .font(NitTheme.mono(NitTheme.Size.caption))
                    .foregroundStyle(NitTheme.dim)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .frame(height: Self.height)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(countdown.title), \(countdown.detail)")
        }
    }

    private var nowPlaying: some View {
        let palette = music.coverPalette
        return VStack(spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(music.songTitle)
                    .font(NitTheme.titleSerif(14))
                    .foregroundStyle(palette.primaryText)
                    .layoutPriority(1)
                if !music.artistName.isEmpty {
                    Text(music.artistName)
                        .font(NitTheme.mono(NitTheme.Size.caption))
                        .foregroundStyle(palette.secondaryText)
                }
            }
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity)

            // Where the song is, drawn from the playback clock rather than ticked by timers
            TimelineView(.animation(minimumInterval: 0.25, paused: !music.isPlaying)) { timeline in
                let duration = max(music.songDuration, 0)
                let progress = duration > 0
                    ? min(max(music.estimatedPlaybackPosition(at: timeline.date) / duration, 0), 1) : 0
                GeometryReader { geo in
                    Capsule().fill(palette.secondaryText.opacity(0.25))
                        .overlay(alignment: .leading) {
                            Capsule().fill(palette.accent)
                                .frame(width: geo.size.width * progress)
                        }
                }
                .frame(height: 2)
            }
        }
        .frame(height: Self.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([music.songTitle, music.artistName].filter { !$0.isEmpty }.joined(separator: " by "))
    }
}
