//
//  NowPlayingDecoder.swift
//  NitNotch
//
//  The bundled mediaremote-adapter streams the system's Now Playing state as one JSON
//  object per line: `{"payload": {…}, "diff": true|false}`. A full message replaces the
//  state; a diff carries only what changed. These are the pure halves of reading it.
//

import Foundation

/// Cuts a byte stream into lines; a line may arrive across several reads.
struct LineSplitter {
    private var pending = Data()

    mutating func append(_ chunk: Data) -> [Data] {
        pending.append(chunk)
        var lines: [Data] = []
        while let newline = pending.firstIndex(of: 0x0A) {
            let line = pending[pending.startIndex..<newline]
            if !line.isEmpty { lines.append(Data(line)) }
            pending.removeSubrange(pending.startIndex...newline)
        }
        return lines
    }
}

enum NowPlayingDecoder {
    struct Message: Decodable {
        var payload: Payload
        var diff: Bool?
    }

    struct Payload: Decodable {
        var title: String?
        var artist: String?
        var album: String?
        var duration: Double?
        var elapsedTime: Double?
        var shuffleMode: Int?
        var repeatMode: Int?
        var artworkData: String?
        var timestamp: String?
        var playbackRate: Double?
        var playing: Bool?
        var parentApplicationBundleIdentifier: String?
        var bundleIdentifier: String?
        var volume: Double?
    }

    nonisolated(unsafe) private static let iso = ISO8601DateFormatter()

    static func message(from line: Data) -> Message? {
        try? JSONDecoder().decode(Message.self, from: line)
    }

    /// The state after `message`, given the state before it.
    static func apply(_ message: Message, to previous: PlayerSnapshot, now: Date = Date()) -> PlayerSnapshot {
        let p = message.payload
        let isDiff = message.diff ?? false
        // A full message starts from nothing; a diff from what we had
        var next = isDiff ? previous : PlayerSnapshot(bundleID: previous.bundleID, reportedAt: now)

        if let app = p.parentApplicationBundleIdentifier ?? p.bundleIdentifier { next.bundleID = app }
        if let title = p.title { next.title = title }
        if let artist = p.artist { next.artist = artist }
        if let album = p.album { next.album = album }
        if let duration = p.duration { next.duration = duration }
        if let rate = p.playbackRate { next.rate = rate }
        if let volume = p.volume { next.volume = volume }
        // MediaRemote: shuffle 1 is off; repeat 1 off, 2 one, 3 all
        if let shuffle = p.shuffleMode { next.isShuffled = shuffle != 1 }
        if let mode = p.repeatMode { next.repeatMode = RepeatMode(rawValue: mode) ?? .off }
        if let art = p.artworkData {
            next.artwork = Data(base64Encoded: art.trimmingCharacters(in: .whitespacesAndNewlines)).map { .data($0) }
        }

        let reportedAt = p.timestamp.flatMap { iso.date(from: $0) }
        if let elapsed = p.elapsedTime {
            next.elapsed = elapsed
            next.reportedAt = reportedAt ?? now
        } else if isDiff, let playing = p.playing, playing != previous.isPlaying {
            // Started or stopped without a position: carry on from where it had got to
            next.elapsed = previous.position(at: now)
            next.reportedAt = now
        }
        if let playing = p.playing { next.isPlaying = playing }
        return next
    }
}
