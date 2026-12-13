//
//  NitDefaults.swift
//  NitNotch
//
//  Settings added by the NitNotch redesign.
//

import Defaults
import Foundation

extension Defaults.Keys {
    /// Album-colour glow drawn around the notch in a click-through window.
    static let albumAura = Key<Bool>("albumAura", default: true)
    /// Focus timer length in minutes.
    static let focusTimerMinutes = Key<Int>("focusTimerMinutes", default: 25)
    /// Show a glyph when Bluetooth audio connects.
    static let showBudsConnected = Key<Bool>("showBudsConnected", default: true)
    /// Announce the new title in the closed notch when the song changes.
    static let trackChangeFlash = Key<Bool>("trackChangeFlash", default: true)
    /// Swipe to skip, ⌥-scroll for volume, long-press to love, on the closed notch.
    static let musicGestures = Key<Bool>("musicGestures", default: true)
    /// The user's own Spotify app client ID (PKCE, no secret). Never shipped in the repo.
    static let spotifyClientID = Key<String>("spotifyClientID", default: "")
    /// Signed in to Spotify. Kept outside the keychain so launch never waits on it.
    static let spotifyConnected = Key<Bool>("spotifyConnected", default: false)
    /// Times the player has opened; the gesture hints stop showing after a few.
    static let playerOpenCount = Key<Int>("playerOpenCount", default: 0)
    /// Hold back the track-change flash while the microphone is in use (calls, meetings).
    static let quietDuringCalls = Key<Bool>("quietDuringCalls", default: true)
    /// Keep a private, on-device list of today's songs.
    static let listeningLog = Key<Bool>("listeningLog", default: true)
    /// What the closed notch shows while music plays (lyrics, when on, take precedence).
    static let closedNowPlaying = Key<ClosedNowPlaying>("closedNowPlaying", default: .record)
    /// How the open player looks: a record from a sleeve, the cover alone, or lyrics first.
    static let playerStyle = Key<PlayerStyle>("playerStyle", default: .vinyl)
    /// How much the notch moves: bounce, spin and pulse at Full; none at Minimal.
    static let motionIntensity = Key<MotionIntensity>("motionIntensity", default: .full)
    /// Where the open notch takes its colours from.
    static let colorMode = Key<NotchColorMode>("colorMode", default: .cover)
    /// Hovering the closed notch first grows it a little to show the song, then opens it.
    static let peekOnHover = Key<Bool>("peekOnHover", default: true)
    // Developer features, each off until turned on in Settings → Developer
    /// Claude Code and Codex: say when an agent is done or needs you.
    static let agentAlerts = Key<Bool>("agentAlerts", default: false)
    /// Say when a terminal command that ran a while finishes.
    static let terminalAlerts = Key<Bool>("terminalAlerts", default: false)
    static let terminalMinSeconds = Key<Int>("terminalMinSeconds", default: 10)
    /// Say when a GitHub Actions run in a watched repo finishes.
    static let githubAlerts = Key<Bool>("githubAlerts", default: false)
    static let githubRepos = Key<[String]>("githubRepos", default: [])
    /// Where an agent event was last heard from, per source, to show "Connected".
    static let agentLastSeen = Key<[String: Date]>("agentLastSeen", default: [:])
    /// Where the current lyric line shows while the notch is closed.
    static let closedLyrics = Key<ClosedLyricsPlacement>("closedLyrics", default: .off)
}

enum ClosedNowPlaying: String, CaseIterable, Defaults.Serializable {
    /// The spinning record and the pulse bars.
    case record
    /// The record and the song's title and artist.
    case title
    /// Nothing; the notch stays black while music plays.
    case nothing

    var label: String {
        switch self {
        case .record: "Record and pulse"
        case .title: "Title"
        case .nothing: "Nothing"
        }
    }
}

enum PlayerStyle: String, CaseIterable, Defaults.Serializable {
    case vinyl, cover, lyrics

    var label: String {
        switch self {
        case .vinyl: "Vinyl"
        case .cover: "Cover"
        case .lyrics: "Lyrics"
        }
    }

    /// The record slides out of the sleeve only in the vinyl style.
    var showsRecord: Bool { self != .cover }
}

enum MotionIntensity: String, CaseIterable, Defaults.Serializable {
    case full, subtle, minimal

    var label: String {
        switch self {
        case .full: "Full"
        case .subtle: "Subtle"
        case .minimal: "Minimal"
        }
    }
}

enum NotchColorMode: String, CaseIterable, Defaults.Serializable {
    case cover, accent, monochrome

    var label: String {
        switch self {
        case .cover: "From the cover"
        case .accent: "Accent colour"
        case .monochrome: "Monochrome"
        }
    }
}

enum ClosedLyricsPlacement: String, CaseIterable, Defaults.Serializable {
    case off, left, right, under

    var label: String {
        switch self {
        case .off: "Off"
        case .left: "Left of the notch"
        case .right: "Right of the notch"
        case .under: "Under the notch"
        }
    }
}
