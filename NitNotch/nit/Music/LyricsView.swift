//
//  LyricsView.swift
//  NitNotch
//
//  Lyrics mode: the current line large in serif, the next one waiting below,
//  the previous one drifting up and out. All in the cover's colours.
//

import SwiftUI

struct LyricsView: View {
    @ObservedObject var musicManager = MusicManager.shared

    var body: some View {
        let palette = musicManager.coverPalette
        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let lines = currentLines(at: timeline.date)
            VStack(alignment: .leading, spacing: 6) {
                if let message = lines.message {
                    Text(message)
                        .font(NitTheme.titleSerif(18))
                        .foregroundStyle(palette.secondaryText)
                } else {
                    Text(lines.previous)
                        .font(NitTheme.titleSerif(13))
                        .foregroundStyle(palette.secondaryText.opacity(0.5))
                        .lineLimit(1)
                    Text(lines.current)
                        .font(NitTheme.titleSerif(24))
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .id(lines.index)
                        .transition(.asymmetric(
                            insertion: .move(edge: .bottom).combined(with: .opacity),
                            removal: .move(edge: .top).combined(with: .opacity)
                        ))
                    Text(lines.next)
                        .font(NitTheme.titleSerif(15))
                        .foregroundStyle(palette.secondaryText)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .animation(NitTheme.openSpring, value: lines.index)
        }
        .clipped()
        .onAppear { musicManager.requestLyrics() }
        .onDisappear { musicManager.lyricsRequested = false }
        .onChange(of: musicManager.songTitle) { musicManager.requestLyrics() }
    }

    private struct Lines {
        var index = 0
        var previous = ""
        var current = ""
        var next = ""
        var message: String?
    }

    private func currentLines(at date: Date) -> Lines {
        if musicManager.isFetchingLyrics { return Lines(message: "Finding the words…") }
        let position = musicManager.estimatedPlaybackPosition(at: date)

        // Synced: the line whose timestamp we've passed
        let synced = musicManager.syncedLyrics.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        if !synced.isEmpty {
            let index = synced.lastIndex { $0.time <= position } ?? 0
            return Lines(
                index: index,
                previous: index > 0 ? synced[index - 1].text : "",
                current: synced[index].text,
                next: index + 1 < synced.count ? synced[index + 1].text : ""
            )
        }

        // Unsynced: estimate the line from how far into the song we are
        let plain = musicManager.currentLyrics
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !plain.isEmpty else { return Lines(message: "No lyrics for this one.") }
        let duration = max(musicManager.songDuration, 1)
        let index = min(Int(Double(plain.count) * position / duration), plain.count - 1)
        return Lines(
            index: index,
            previous: index > 0 ? plain[index - 1] : "",
            current: plain[index],
            next: index + 1 < plain.count ? plain[index + 1] : ""
        )
    }
}
