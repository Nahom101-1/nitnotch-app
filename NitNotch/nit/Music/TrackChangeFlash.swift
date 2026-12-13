//
//  TrackChangeFlash.swift
//  NitNotch
//
//  When the song changes, the closed notch briefly announces the new title.
//

import Combine
import Defaults
import SwiftUI

@MainActor
final class TrackChangeFlash: ObservableObject {
    static let shared = TrackChangeFlash()

    struct Track: Hashable {
        let title: String
        let artist: String
    }

    /// The track being announced, for `displayDuration` after it starts.
    @Published private(set) var track: Track?

    private let displayDuration: TimeInterval = 2.8
    private var hideTask: Task<Void, Never>?
    private var cancellable: AnyCancellable?

    private init() {}

    func start() {
        let music = MusicManager.shared
        cancellable = music.$songTitle
            .combineLatest(music.$artistName)
            .map { Track(title: $0, artist: $1) }
            .removeDuplicates()
            // Title and artist update separately; let both land before announcing
            .debounce(for: .milliseconds(250), scheduler: RunLoop.main)
            .dropFirst()
            .sink { [weak self] track in self?.announce(track) }
    }

    /// True while the flash was asked for by the shortcut, so it shows even where the
    /// closed-notch style would hide it.
    @Published private(set) var isReplay = false

    /// Shows the current track again (the keyboard shortcut), even with the flash turned off.
    func replay() {
        let music = MusicManager.shared
        isReplay = true
        show(Track(title: music.songTitle, artist: music.artistName))
    }

    private func announce(_ track: Track) {
        guard Defaults[.trackChangeFlash], MusicManager.shared.isPlaying else { return }
        isReplay = false
        // A song change mid-call isn't worth drawing the eye to the camera
        if Defaults[.quietDuringCalls], CallDetector.isMicrophoneInUse { return }
        // Skipping through songs shouldn't flash at every one
        let now = Date()
        guard !Self.isTooSoon(after: lastAnnounced, now: now) else { return }
        lastAnnounced = now
        show(track)
    }

    private var lastAnnounced: Date?
    nonisolated static let minimumGap: TimeInterval = 10

    nonisolated static func isTooSoon(after last: Date?, now: Date) -> Bool {
        guard let last else { return false }
        return now.timeIntervalSince(last) < minimumGap
    }

    private func show(_ track: Track) {
        guard !track.title.isEmpty else { return }
        withAnimation(NitTheme.openSpring) { self.track = track }
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(self?.displayDuration ?? 2.8))
            guard !Task.isCancelled else { return }
            withAnimation(NitTheme.openSpring) { self?.track = nil }
            self?.isReplay = false
        }
    }
}
