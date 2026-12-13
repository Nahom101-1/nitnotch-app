//
//  ScriptedPlayer.swift
//  NitNotch
//
//  Spotify and Apple Music, described as data: the notification each posts when its state
//  changes, the AppleScript that reads the state, how to read the reply, and the scripts
//  for each command. `ScriptedPlayerSource` runs any of them.
//

import AppKit

struct ScriptedPlayer {
    let bundleID: String
    /// The name AppleScript addresses it by.
    let appName: String
    /// Distributed notification posted on every play, pause and track change.
    let notification: String
    let capabilities: PlayerCapabilities
    /// How long to wait after a command before reading the new state.
    let settleTime: Duration
    /// Returns one list; see `snapshot(from:)` for the order.
    let stateScript: String
    let parse: (NSAppleEventDescriptor) -> PlayerSnapshot?
    let commandScript: (PlayerCommand) -> String?

    /// Wraps statements in a `tell` that does nothing if the app isn't open.
    fileprivate static func tell(_ app: String, _ body: String) -> String {
        """
        tell application "\(app)"
            if it is running then
                \(body)
            end if
        end tell
        """
    }
}

extension ScriptedPlayer {
    /// Just the volume, 0-100.
    var volumeScript: String { Self.tell(appName, "return sound volume") }

    /// Apple Music's own lyrics for the current song (often empty).
    static let appleMusicLyricsScript = tell("Music", """
        try
            return lyrics of current track
        on error
            return ""
        end try
        """)
}

// MARK: - Spotify

extension ScriptedPlayer {
    static let spotify = ScriptedPlayer(
        bundleID: "com.spotify.client",
        appName: "Spotify",
        notification: "com.spotify.client.PlaybackStateChanged",
        capabilities: [.volume],
        settleTime: .milliseconds(25),
        stateScript: tell("Spotify", """
            try
                set t to current track
                return {player state is playing, name of t, artist of t, album of t, player position, ¬
                    duration of t, shuffling, repeating, sound volume, artwork url of t}
            on error
                return {}
            end try
            """),
        parse: { list in
            // {playing, title, artist, album, position s, duration ms, shuffle, repeat, volume 0-100, artwork url}
            guard list.numberOfItems >= 10 else { return nil }
            var s = PlayerSnapshot(bundleID: "com.spotify.client")
            s.isPlaying = list.atIndex(1)?.booleanValue ?? false
            s.title = list.atIndex(2)?.stringValue ?? ""
            s.artist = list.atIndex(3)?.stringValue ?? ""
            s.album = list.atIndex(4)?.stringValue ?? ""
            s.elapsed = list.atIndex(5)?.doubleValue ?? 0
            s.duration = (list.atIndex(6)?.doubleValue ?? 0) / 1000
            s.isShuffled = list.atIndex(7)?.booleanValue ?? false
            s.repeatMode = list.atIndex(8)?.booleanValue == true ? .all : .off
            s.volume = (list.atIndex(9)?.doubleValue).map { $0 / 100 }
            s.artwork = list.atIndex(10)?.stringValue.flatMap(URL.init(string:)).map { .url($0) }
            return s
        },
        commandScript: { command in
            let body: String
            switch command {
            case .play: body = "play"
            case .pause: body = "pause"
            case .toggle: body = "playpause"
            case .next: body = "next track"
            case .previous: body = "previous track"
            case .seek(let time): body = "set player position to \(time)"
            case .shuffle(let on): body = "set shuffling to \(on)"
            // Spotify's scripting only knows repeat on or off
            case .repeatMode(let mode): body = "set repeating to \(mode != .off)"
            case .volume(let level): body = "set sound volume to \(Int((min(max(level, 0), 1) * 100).rounded()))"
            case .favorite: return nil
            }
            return tell("Spotify", body)
        }
    )
}

// MARK: - Apple Music

extension ScriptedPlayer {
    static let appleMusic = ScriptedPlayer(
        bundleID: "com.apple.Music",
        appName: "Music",
        notification: "com.apple.Music.playerInfo",
        capabilities: [.volume, .favorite],
        settleTime: .milliseconds(150),
        stateScript: tell("Music", """
            try
                set t to current track
                set art to missing value
                try
                    set art to data of artwork 1 of t
                end try
                return {player state is playing, name of t, artist of t, album of t, player position, ¬
                    duration of t, shuffle enabled, song repeat as text, sound volume, favorited of t, art}
            on error
                return {}
            end try
            """),
        parse: { list in
            // {playing, title, artist, album, position s, duration s, shuffle, "off"|"one"|"all", volume 0-100, favourite, artwork data}
            guard list.numberOfItems >= 11 else { return nil }
            var s = PlayerSnapshot(bundleID: "com.apple.Music")
            s.isPlaying = list.atIndex(1)?.booleanValue ?? false
            s.title = list.atIndex(2)?.stringValue ?? ""
            s.artist = list.atIndex(3)?.stringValue ?? ""
            s.album = list.atIndex(4)?.stringValue ?? ""
            s.elapsed = list.atIndex(5)?.doubleValue ?? 0
            s.duration = list.atIndex(6)?.doubleValue ?? 0
            s.isShuffled = list.atIndex(7)?.booleanValue ?? false
            switch list.atIndex(8)?.stringValue {
            case "one": s.repeatMode = .one
            case "all": s.repeatMode = .all
            default: s.repeatMode = .off
            }
            s.volume = (list.atIndex(9)?.doubleValue).map { $0 / 100 }
            s.isFavorite = list.atIndex(10)?.booleanValue ?? false
            if let art = list.atIndex(11), art.descriptorType != typeType, !art.data.isEmpty {
                s.artwork = .data(art.data)
            }
            return s
        },
        commandScript: { command in
            let body: String
            switch command {
            case .play: body = "play"
            case .pause: body = "pause"
            case .toggle: body = "playpause"
            case .next: body = "next track"
            case .previous: body = "previous track"
            case .seek(let time): body = "set player position to \(time)"
            case .shuffle(let on): body = "set shuffle enabled to \(on)"
            case .repeatMode(let mode):
                body = "set song repeat to \(mode == .one ? "one" : mode == .all ? "all" : "off")"
            case .volume(let level): body = "set sound volume to \(Int((min(max(level, 0), 1) * 100).rounded()))"
            case .favorite(let on): body = "try\nset favorited of current track to \(on)\nend try"
            }
            return tell("Music", body)
        }
    )
}

private extension NSAppleEventDescriptor {
    /// Numbers come back as integers or reals depending on the value.
    var doubleValue: Double? {
        switch descriptorType {
        case typeIEEE64BitFloatingPoint, typeIEEE32BitFloatingPoint, typeSInt32, typeSInt16, typeSInt64, typeUInt32:
            return coerce(toDescriptorType: typeIEEE64BitFloatingPoint).flatMap { d in
                d.data.withUnsafeBytes { $0.load(as: Double.self) }
            }
        default:
            return nil
        }
    }
}
