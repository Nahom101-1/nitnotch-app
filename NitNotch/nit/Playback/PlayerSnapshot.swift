//
//  PlayerSnapshot.swift
//  NitNotch
//
//  What a music player is doing at one moment, and what NitNotch can ask it to do.
//  Every source (the system's Now Playing, Spotify, Apple Music) reports snapshots and
//  takes commands; MusicManager turns snapshots into what the notch shows.
//

import AppKit
import Combine

/// Raw values are MediaRemote's.
enum RepeatMode: Int, Codable {
    case off = 1
    case one = 2
    case all = 3
}

struct PlayerSnapshot: Equatable {
    enum Artwork: Equatable {
        case data(Data)
        case url(URL)
    }

    var bundleID: String
    var title = ""
    var artist = ""
    var album = ""
    var duration: TimeInterval = 0
    /// Position at `reportedAt`; between reports it advances at `rate` while playing.
    var elapsed: TimeInterval = 0
    var reportedAt = Date()
    var rate: Double = 1
    var isPlaying = false
    var isShuffled = false
    var repeatMode: RepeatMode = .off
    /// 0…1, when the player reports it.
    var volume: Double?
    var isFavorite = false
    var artwork: Artwork?

    /// Where playback is at `date`, never past the end.
    func position(at date: Date = Date()) -> TimeInterval {
        guard isPlaying else { return min(elapsed, duration) }
        let moved = elapsed + date.timeIntervalSince(reportedAt) * rate
        return duration > 0 ? min(max(0, moved), duration) : max(0, moved)
    }

    /// The same song, by what's shown about it (artwork can arrive later).
    func isSameTrack(as other: PlayerSnapshot) -> Bool {
        title == other.title && artist == other.artist && album == other.album && bundleID == other.bundleID
    }
}

enum PlayerCommand: Equatable {
    case play, pause, toggle, next, previous
    case seek(TimeInterval)
    case shuffle(Bool)
    case repeatMode(RepeatMode)
    case volume(Double)
    case favorite(Bool)
}

struct PlayerCapabilities: OptionSet {
    let rawValue: Int
    static let volume = PlayerCapabilities(rawValue: 1 << 0)
    static let favorite = PlayerCapabilities(rawValue: 1 << 1)
}

/// A place snapshots come from and commands go to.
@MainActor
protocol MusicSource: AnyObject {
    /// Every change, starting with the current state once started.
    var snapshots: AnyPublisher<PlayerSnapshot, Never> { get }
    /// What the player behind the latest snapshot supports beyond play, skip and seek.
    var capabilities: PlayerCapabilities { get }
    /// Whether the player app is open (Now Playing: whether anything is reporting).
    var isPlayerRunning: Bool { get }
    func start()
    func stop()
    /// Asks the player for its state now, outside its own notifications.
    func refresh() async
    func perform(_ command: PlayerCommand) async
}
