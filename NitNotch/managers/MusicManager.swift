//
//  MusicManager.swift
//  NitNotch
//
//  What's playing, as the notch shows it. One `MusicSource` (the system's Now Playing,
//  Spotify or Apple Music, as chosen in settings) reports snapshots; this turns them into
//  published state, loads the cover and its colours, and finds lyrics.
//

import AppKit
import Combine
import Defaults
import SwiftUI

/// The sleeve before any song: NitNotch's own record, not a stock symbol.
let defaultImage: NSImage = NSImage(named: "AppMark")
    ?? NSImage(systemSymbolName: "opticaldisc", accessibilityDescription: "No album art")!

@MainActor
final class MusicManager: ObservableObject {
    static let shared = MusicManager()

    // MARK: - What's playing

    @Published var songTitle = ""
    @Published var artistName = ""
    @Published var album = ""
    @Published var bundleIdentifier: String?
    @Published var isPlaying = false
    /// True a while after playback stops (`waitInterval`), when the notch can stop showing music.
    @Published var isPlayerIdle = true
    @Published var songDuration: TimeInterval = 0
    @Published var elapsedTime: TimeInterval = 0
    @Published var playbackRate: Double = 1
    @Published var isShuffled = false
    @Published var repeatMode: RepeatMode = .off
    @Published var volume: Double = 0.5
    @Published var volumeControlSupported = false
    @Published var canFavoriteTrack = false
    @Published var isFavoriteTrack = false

    // MARK: - Cover and colours

    @Published var albumArt: NSImage = defaultImage
    /// The player's app icon stands in when a song has no cover.
    @Published var usingAppIconForArtwork = false
    /// Small cover, wash texture and colours for the current art; see `CoverRender`.
    @Published private(set) var coverRender: CoverRender?
    /// Three dominant album colours, largest cluster first; drives the aura and accents.
    @Published var auraColors: [NSColor] = NitTheme.defaultAura
    /// Colours for the whole Now Playing page, painted from the cover.
    @Published var coverPalette: CoverPalette = .neutral

    // MARK: - Lyrics

    @Published var currentLyrics = ""
    @Published var syncedLyrics: [(time: Double, text: String)] = []
    @Published var isFetchingLyrics = false
    /// Set while NitNotch's lyrics mode is open, so lyrics load even with the setting off.
    var lyricsRequested = false

    /// macOS refused the adapter the system's Now Playing; Apple Music is used instead.
    private(set) var isNowPlayingDeprecated = false

    // MARK: - Private

    private var source: (any MusicSource)?
    private var sourceSubscription: AnyCancellable?
    private var cancellables = Set<AnyCancellable>()
    /// The latest snapshot; position estimates use its report time.
    private var snapshot = PlayerSnapshot(bundleID: "")
    private var shownArtwork: PlayerSnapshot.Artwork?
    private var artworkTask: Task<Void, Never>?
    private var lyricsTask: Task<Void, Never>?
    private var idleTask: Task<Void, Never>?
    /// The last downloaded cover, so a URL isn't fetched again for every state report.
    private var fetchedCover: (url: URL, image: NSImage)?

    private init() {
        NotificationCenter.default.publisher(for: .mediaControllerChanged)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.chooseSource() } }
            .store(in: &cancellables)
        // A player that quits stops playing, whatever it last reported
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didTerminateApplicationNotification)
            .compactMap { ($0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] bundleID in
                MainActor.assumeIsolated {
                    guard let self, bundleID == self.bundleIdentifier, self.isPlaying else { return }
                    self.setPlaying(false)
                }
            }
            .store(in: &cancellables)
        Defaults.publisher(.colorMode, options: [])
            .map(\.newValue)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] mode in MainActor.assumeIsolated { self?.applyColors(from: self?.coverRender, mode: mode) } }
            .store(in: &cancellables)

        Task {
            isNowPlayingDeprecated = !(await NowPlayingAvailability.check())
            chooseSource()
        }
    }

    func destroy() {
        source?.stop()
        source = nil
        sourceSubscription = nil
        cancellables.removeAll()
        [artworkTask, lyricsTask, idleTask].forEach { $0?.cancel() }
    }

    // MARK: - Source

    private func chooseSource() {
        source?.stop()
        var kind = Defaults[.mediaController]
        if kind == .nowPlaying && isNowPlayingDeprecated { kind = .appleMusic }
        let next: any MusicSource
        switch kind {
        case .spotify: next = ScriptedPlayerSource(player: .spotify)
        case .appleMusic: next = ScriptedPlayerSource(player: .appleMusic)
        case .nowPlaying, .youtubeMusic: next = SystemNowPlayingSource()
        }
        source = next
        sourceSubscription = next.snapshots.sink { [weak self] snapshot in
            MainActor.assumeIsolated { self?.show(snapshot) }
        }
        next.start()
    }

    private func show(_ new: PlayerSnapshot) {
        let previous = snapshot
        snapshot = new
        if new.isPlaying != isPlaying { setPlaying(new.isPlaying) }

        let trackChanged = !new.isSameTrack(as: previous)
        if trackChanged || new.artwork != shownArtwork { showArtwork(for: new, trackChanged: trackChanged) }

        set(\.songTitle, new.title)
        set(\.artistName, new.artist)
        set(\.album, new.album)
        set(\.bundleIdentifier, new.bundleID.isEmpty ? nil : new.bundleID)
        set(\.songDuration, new.duration)
        set(\.elapsedTime, new.elapsed)
        set(\.playbackRate, new.rate)
        set(\.isShuffled, new.isShuffled)
        set(\.repeatMode, new.repeatMode)
        set(\.isFavoriteTrack, new.isFavorite)
        if let level = new.volume { set(\.volume, level) }
        let capabilities = source?.capabilities ?? []
        set(\.volumeControlSupported, capabilities.contains(.volume))
        set(\.canFavoriteTrack, capabilities.contains(.favorite))

        if trackChanged { refreshLyrics() }
    }

    /// Publishes only real changes: every publish redraws the views watching this.
    private func set<Value: Equatable>(_ path: ReferenceWritableKeyPath<MusicManager, Value>, _ value: Value) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }

    private func setPlaying(_ playing: Bool) {
        withAnimation(NitMotion.quick) { isPlaying = playing }
        idleTask?.cancel()
        if playing {
            isPlayerIdle = false
        } else {
            idleTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(Defaults[.waitInterval]))
                guard let self, !Task.isCancelled else { return }
                withAnimation { self.isPlayerIdle = !self.isPlaying }
            }
        }
    }

    // MARK: - Position

    func estimatedPlaybackPosition(at date: Date = Date()) -> TimeInterval {
        var s = snapshot
        s.isPlaying = isPlaying
        s.elapsed = elapsedTime
        s.duration = songDuration
        return s.position(at: date)
    }

    // MARK: - Controls

    private func perform(_ command: PlayerCommand) {
        guard let source else { return }
        Task { await source.perform(command) }
    }

    func togglePlay() { perform(.toggle) }
    func nextTrack() { perform(.next) }
    func previousTrack() { perform(.previous) }
    func seek(to position: TimeInterval) { perform(.seek(position)) }
    func toggleShuffle() { perform(.shuffle(!isShuffled)) }

    func skip(seconds: TimeInterval) {
        seek(to: min(max(0, estimatedPlaybackPosition() + seconds), songDuration))
    }

    /// Off → all → one → off, as music apps cycle it.
    func toggleRepeat() {
        perform(.repeatMode(repeatMode == .off ? .all : repeatMode == .all ? .one : .off))
    }

    func setVolume(to level: Double) {
        volume = min(max(level, 0), 1)
        perform(.volume(volume))
    }

    func setFavorite(_ favorite: Bool) {
        guard canFavoriteTrack else { return }
        isFavoriteTrack = favorite
        perform(.favorite(favorite))
    }

    func toggleFavoriteTrack() { setFavorite(!isFavoriteTrack) }

    /// Opens the player app (never starts playback).
    func openMusicApp() {
        guard let bundleIdentifier,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    /// Reads the player's state now (the notch is opening; the app may have changed quietly).
    func forceUpdate() {
        guard let source else { return }
        Task { await source.refresh() }
    }

    /// Reads the volume from Spotify or Music when the system's Now Playing doesn't report it.
    func syncVolumeFromActiveApp() async {
        guard let player = [ScriptedPlayer.spotify, .appleMusic].first(where: { $0.bundleID == bundleIdentifier }),
              let reply = await AppleScriptRunner.run(player.volumeScript) else { return }
        set(\.volume, Double(reply.int32Value) / 100)
    }

    /// Catch up after sleep: the adapter may have died and the player moved on.
    func systemDidWake() {
        (source as? SystemNowPlayingSource)?.ensureRunning()
        forceUpdate()
    }

    // MARK: - Cover

    private func showArtwork(for snapshot: PlayerSnapshot, trackChanged: Bool) {
        artworkTask?.cancel()
        shownArtwork = snapshot.artwork
        switch snapshot.artwork {
        case .data(let data):
            artworkTask = Task.detached(priority: .userInitiated) { [weak self] in
                guard let image = NSImage(data: data), !Task.isCancelled else { return }
                await self?.setCover(image, isAppIcon: false)
            }
        case .url(let url):
            if let fetchedCover, fetchedCover.url == url {
                setCover(fetchedCover.image, isAppIcon: false)
                return
            }
            artworkTask = Task { [weak self] in
                guard let (data, _) = try? await URLSession.shared.data(from: url),
                      let image = NSImage(data: data), !Task.isCancelled else { return }
                self?.fetchedCover = (url, image)
                self?.setCover(image, isAppIcon: false)
            }
        case nil:
            // A new song without a cover: the player's icon rather than the last song's cover
            guard trackChanged, let icon = AppIconAsNSImage(for: snapshot.bundleID) else { return }
            setCover(icon, isAppIcon: true)
        }
    }

    private func setCover(_ image: NSImage, isAppIcon: Bool) {
        usingAppIconForArtwork = isAppIcon
        withAnimation(.smooth) { albumArt = image }
        Task.detached(priority: .userInitiated) { [weak self] in
            guard let render = CoverRender.make(from: image) else { return }
            await self?.apply(render)
        }
    }

    private func apply(_ render: CoverRender) {
        // A newer cover may have arrived while this one was rendering
        guard ObjectIdentifier(albumArt) == render.source else { return }
        coverRender = render
        applyColors(from: render, mode: Defaults[.colorMode])
    }

    /// Palette and aura for `render` under a colour mode; also reruns when the mode changes.
    func applyColors(from render: CoverRender?, mode: NotchColorMode) {
        let clusters = render?.clusters ?? []
        let glow: [NSColor]
        switch mode {
        case .cover: glow = AuraColors.from(clusters)
        case .accent: glow = [NSColor.effectiveAccent, NSColor.effectiveAccent.withAlphaComponent(0.6)]
        case .monochrome: glow = [NSColor(NitTheme.moon), NSColor(NitTheme.moon).withAlphaComponent(0.5)]
        }
        withAnimation(NitMotion.morph) {
            auraColors = glow.isEmpty ? NitTheme.defaultAura : glow
            coverPalette = render == nil && mode == .cover ? .neutral : .styled(clusters: clusters, mode: mode)
        }
    }

    // MARK: - Lyrics

    /// Loads lyrics for the current track now, regardless of the lyrics setting.
    func requestLyrics() {
        lyricsRequested = true
        refreshLyrics()
    }

    /// Looks up lyrics for the current track, if anything shows them. A new track cancels
    /// the lookup in flight, so a slow answer can't land on the wrong song.
    func refreshLyrics() {
        lyricsTask?.cancel()
        currentLyrics = ""
        syncedLyrics = []
        let wanted = Defaults[.enableLyrics] || lyricsRequested || Defaults[.closedLyrics] != .off
            || Defaults[.playerStyle] == .lyrics
        guard wanted, !songTitle.isEmpty else {
            isFetchingLyrics = false
            return
        }
        let (title, artist, duration, app) = (songTitle, artistName, songDuration, bundleIdentifier)
        isFetchingLyrics = true
        lyricsTask = Task { [weak self] in
            var found = Lyrics.Found()
            if app == ScriptedPlayer.appleMusic.bundleID,
               let native = await AppleScriptRunner.run(ScriptedPlayer.appleMusicLyricsScript)?.stringValue?
                   .trimmingCharacters(in: .whitespacesAndNewlines), !native.isEmpty {
                found.plain = native
            } else {
                found = await Lyrics.search(title: title, artist: artist, duration: duration)
            }
            guard let self, !Task.isCancelled else { return }
            self.currentLyrics = found.plain.isEmpty ? found.synced.map(\.text).joined(separator: "\n") : found.plain
            self.syncedLyrics = found.synced.map { ($0.time, $0.text) }
            self.isFetchingLyrics = false
        }
    }

    /// The line being sung at `elapsed`, or the whole text when it isn't timed.
    func lyricLine(at elapsed: Double) -> String {
        guard !syncedLyrics.isEmpty else { return currentLyrics }
        var low = 0, high = syncedLyrics.count - 1, found = 0
        while low <= high {
            let mid = (low + high) / 2
            if syncedLyrics[mid].time <= elapsed { found = mid; low = mid + 1 } else { high = mid - 1 }
        }
        return syncedLyrics[found].text
    }
}

#if DEBUG
extension MusicManager {
    /// Puts a made-up song on, for rendering the website's pictures. Debug builds only.
    func showPreviewSong(title: String, artist: String, album: String, art: NSImage, duration: TimeInterval,
                         elapsed: TimeInterval, lyrics: [(time: Double, text: String)] = []) {
        songTitle = title
        artistName = artist
        self.album = album
        albumArt = art
        isPlaying = false
        isPlayerIdle = false
        songDuration = duration
        elapsedTime = elapsed
        snapshot = PlayerSnapshot(bundleID: "", title: title, artist: artist, album: album, duration: duration,
                                  elapsed: elapsed)
        syncedLyrics = lyrics
        if let render = CoverRender.make(from: art) {
            coverRender = render
            coverPalette = CoverPalette.styled(clusters: render.clusters, mode: .cover)
        }
    }
}
#endif
