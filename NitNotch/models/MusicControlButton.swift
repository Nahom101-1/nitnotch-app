//
//  MusicControlButton.swift
//  NitNotch
//
//  The buttons the player's control row can hold, five positions, in the order chosen
//  in Settings → Music. Raw values are what's saved, so they never change.
//

import Defaults

enum MusicControlButton: String, CaseIterable, Identifiable, Codable, Defaults.Serializable {
    case shuffle, previous, playPause, next, repeatMode, volume, favorite, goBackward, goForward
    /// An empty position.
    case none

    var id: String { rawValue }

    static let defaultLayout: [MusicControlButton] = [.none, .previous, .playPause, .next, .none]
    static let minSlotCount = 3
    static let maxSlotCount = 5

    /// Everything a position can hold, in menu order.
    static let pickerOptions: [MusicControlButton] = [
        .playPause, .previous, .next, .goBackward, .goForward, .shuffle, .repeatMode, .favorite, .volume,
    ]

    var label: String {
        switch self {
        case .shuffle: "Shuffle"
        case .previous: "Previous"
        case .playPause: "Play / Pause"
        case .next: "Next"
        case .repeatMode: "Repeat"
        case .volume: "Volume"
        case .favorite: "Favourite"
        case .goBackward: "Back 15 seconds"
        case .goForward: "Forward 15 seconds"
        case .none: "Nothing"
        }
    }

    var iconName: String {
        switch self {
        case .shuffle: "shuffle"
        case .previous: "backward.fill"
        case .playPause: "play.fill"
        case .next: "forward.fill"
        case .repeatMode: "repeat"
        case .volume: "speaker.wave.2.fill"
        case .favorite: "heart"
        case .goBackward: "gobackward.15"
        case .goForward: "goforward.15"
        case .none: ""
        }
    }

    var prefersLargeScale: Bool { self == .playPause }
}
