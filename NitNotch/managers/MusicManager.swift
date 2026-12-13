//
//  MusicManager.swift
//  NitNotch
//
//  Created by Harsh Vardhan  Goswami  on 03/08/24.
//
import AppKit
import Combine
import Defaults
import SwiftUI

/// The sleeve before any song: NitNotch's own record, not a stock symbol.
let defaultImage: NSImage = NSImage(named: "AppMark")
    ?? NSImage(systemSymbolName: "opticaldisc", accessibilityDescription: "No album art")!

class MusicManager: ObservableObject {
    // MARK: - Properties
    static let shared = MusicManager()
    private var cancellables = Set<AnyCancellable>()
    private var controllerCancellables = Set<AnyCancellable>()
    private var debounceIdleTask: Task<Void, Never>?

    // Helper to check if macOS has removed support for NowPlayingController
    public private(set) var isNowPlayingDeprecated: Bool = false
    private let mediaChecker = MediaChecker()

    // Active controller
    private var activeController: (any MediaControllerProtocol)?

    // Published properties for UI
    @Published var songTitle: String = ""
    @Published var artistName: String = ""
    @Published var albumArt: NSImage = defaultImage
    @Published var isPlaying = false
    @Published var album: String = ""
    @Published var isPlayerIdle: Bool = true
    @Published var animations: NotchAnimations = .init()
    @Published var avgColor: NSColor = .white
    /// Three dominant album colours, largest cluster first; drives the aura and accents.
    @Published var auraColors: [NSColor] = NitTheme.defaultAura
    /// Colours for the whole Now Playing page, painted from the cover.
    @Published var coverPalette: CoverPalette = .neutral
    @Published var bundleIdentifier: String? = nil
    @Published var songDuration: TimeInterval = 0
    @Published var elapsedTime: TimeInterval = 0
    /// When `elapsedTime` was measured. Not published: views read it through their own
    /// timelines, and publishing it redrew the whole notch on every playback update.
    var timestampDate: Date = .init()
    @Published var playbackRate: Double = 1
    @Published var isShuffled: Bool = false
    @Published var repeatMode: RepeatMode = .off
    @Published var volume: Double = 0.5
    @Published var volumeControlSupported: Bool = true
    @ObservedObject var coordinator = NotchCoordinator.shared
    @Published var usingAppIconForArtwork: Bool = false
    @Published var currentLyrics: String = ""
    @Published var isFetchingLyrics: Bool = false
    @Published var syncedLyrics: [(time: Double, text: String)] = []
    @Published var canFavoriteTrack: Bool = false
    @Published var isFavoriteTrack: Bool = false

    private var artworkData: Data? = nil

    // Store last values at the time artwork was changed
    private var lastArtworkTitle: String = ""
    private var lastArtworkArtist: String = ""
    private var lastArtworkAlbum: String = "Self Love"
    private var lastArtworkBundleIdentifier: String? = nil

    @Published var isFlipping: Bool = false
    private var flipWorkItem: DispatchWorkItem?

    @Published var isTransitioning: Bool = false
    private var transitionWorkItem: DispatchWorkItem?

    // MARK: - Initialization
    init() {
        // Listen for changes to the default controller preference
        NotificationCenter.default.publisher(for: Notification.Name.mediaControllerChanged)
            .sink { [weak self] _ in
                self?.setActiveControllerBasedOnPreference()
            }
            .store(in: &cancellables)

        // A player that quits stops playing; its last state would otherwise stay "playing"
        NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.didTerminateApplicationNotification)
            .compactMap { ($0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] bundleID in self?.playerQuit(bundleID: bundleID) }
            .store(in: &cancellables)

        // Recolour the current song as soon as the colour mode changes
        Defaults.publisher(.colorMode, options: [])
            .map(\.newValue)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] mode in self?.applyColors(from: self?.coverRender, mode: mode) }
            .store(in: &cancellables)

        // Initialize deprecation check asynchronously
        Task { @MainActor in
            do {
                self.isNowPlayingDeprecated = try await self.mediaChecker.checkDeprecationStatus()
                print("Deprecation check completed: \(self.isNowPlayingDeprecated)")
            } catch {
                print("Failed to check deprecation status: \(error). Defaulting to false.")
                self.isNowPlayingDeprecated = false
            }
            
            // Initialize the active controller after deprecation check
            self.setActiveControllerBasedOnPreference()
        }
    }

    deinit {
        destroy()
    }
    
    public func destroy() {
        debounceIdleTask?.cancel()
        cancellables.removeAll()
        controllerCancellables.removeAll()
        flipWorkItem?.cancel()
        transitionWorkItem?.cancel()

        // Release active controller
        activeController = nil
    }

    // MARK: - Setup Methods
    private func createController(for type: MediaControllerType) -> (any MediaControllerProtocol)? {
        // Cleanup previous controller
        if activeController != nil {
            controllerCancellables.removeAll()
            activeController = nil
        }

        let newController: (any MediaControllerProtocol)?

        switch type {
        case .nowPlaying:
            // Only create NowPlayingController if not deprecated on this macOS version
            if !self.isNowPlayingDeprecated {
                newController = NowPlayingController()
            } else {
                return nil
            }
        case .appleMusic:
            newController = AppleMusicController()
        case .spotify:
            newController = SpotifyController()
        case .youtubeMusic:
            newController = YouTubeMusicController()
        }

        // Set up state observation for the new controller
        if let controller = newController {
            controller.playbackStatePublisher
                .receive(on: DispatchQueue.main)
                .sink { [weak self] state in
                    guard let self = self,
                          self.activeController === controller else { return }
                    self.updateFromPlaybackState(state)
                }
                .store(in: &controllerCancellables)
        }

        return newController
    }

    private func setActiveControllerBasedOnPreference() {
        let preferredType = Defaults[.mediaController]
        print("Preferred Media Controller: \(preferredType)")

        // If NowPlaying is deprecated but that's the preference, use Apple Music instead
        let controllerType = (self.isNowPlayingDeprecated && preferredType == .nowPlaying)
            ? .appleMusic
            : preferredType

        if let controller = createController(for: controllerType) {
            setActiveController(controller)
        } else if controllerType != .appleMusic, let fallbackController = createController(for: .appleMusic) {
            // Fallback to Apple Music if preferred controller couldn't be created
            setActiveController(fallbackController)
        }
    }

    private func setActiveController(_ controller: any MediaControllerProtocol) {
        // Cancel any existing flip animation
        flipWorkItem?.cancel()

        // Set new active controller
        activeController = controller
        
        self.canFavoriteTrack = controller.supportsFavorite

        // Get current state from active controller
        forceUpdate()
    }

    // MARK: - Update Methods
    @MainActor
    private func updateFromPlaybackState(_ state: PlaybackState) {
        // Check for playback state changes (playing/paused)
        if state.isPlaying != self.isPlaying {
            NSLog("Playback state changed: \(state.isPlaying ? "Playing" : "Paused")")
            withAnimation(NitMotion.quick) {
                self.isPlaying = state.isPlaying
                self.updateIdleState(state: state.isPlaying)
            }
        }

        // Check for changes in track metadata using last artwork change values
        let titleChanged = state.title != self.lastArtworkTitle
        let artistChanged = state.artist != self.lastArtworkArtist
        let albumChanged = state.album != self.lastArtworkAlbum
        let bundleChanged = state.bundleIdentifier != self.lastArtworkBundleIdentifier

        // Check for artwork changes
        let artworkChanged = state.artwork != nil && state.artwork != self.artworkData
        let hasContentChange = titleChanged || artistChanged || albumChanged || artworkChanged || bundleChanged

        // Handle artwork and visual transitions for changed content
        if hasContentChange {
            self.triggerFlipAnimation()

            if artworkChanged, let artwork = state.artwork {
                self.updateArtwork(artwork)
            } else if state.artwork == nil {
                // Try to use app icon if no artwork but track changed
                if let appIconImage = AppIconAsNSImage(for: state.bundleIdentifier) {
                    self.usingAppIconForArtwork = true
                    self.updateAlbumArt(newAlbumArt: appIconImage)
                }
            }
            self.artworkData = state.artwork

            if artworkChanged || state.artwork == nil {
                // Update last artwork change values
                self.lastArtworkTitle = state.title
                self.lastArtworkArtist = state.artist
                self.lastArtworkAlbum = state.album
                self.lastArtworkBundleIdentifier = state.bundleIdentifier
            }

            // Fetch lyrics on content change
            self.fetchLyricsIfAvailable(bundleIdentifier: state.bundleIdentifier, title: state.title, artist: state.artist)
        }

        let timeChanged = state.currentTime != self.elapsedTime
        let durationChanged = state.duration != self.songDuration
        let playbackRateChanged = state.playbackRate != self.playbackRate
        let shuffleChanged = state.isShuffled != self.isShuffled
        let repeatModeChanged = state.repeatMode != self.repeatMode
        let volumeChanged = state.volume != self.volume
        
        if state.title != self.songTitle {
            self.songTitle = state.title
        }

        if state.artist != self.artistName {
            self.artistName = state.artist
        }

        if state.album != self.album {
            self.album = state.album
        }

        if timeChanged {
            self.elapsedTime = state.currentTime
        }

        if durationChanged {
            self.songDuration = state.duration
        }

        if playbackRateChanged {
            self.playbackRate = state.playbackRate
        }
        
        if shuffleChanged {
            self.isShuffled = state.isShuffled
        }

        if state.bundleIdentifier != self.bundleIdentifier {
            self.bundleIdentifier = state.bundleIdentifier
            // Update volume control support from active controller
            self.volumeControlSupported = activeController?.supportsVolumeControl ?? false
        }

        if repeatModeChanged {
            self.repeatMode = state.repeatMode
        }
        if state.isFavorite != self.isFavoriteTrack {
            self.isFavoriteTrack = state.isFavorite
        }
        
        if volumeChanged {
            self.volume = state.volume
        }
        
        self.timestampDate = state.lastUpdated
    }

    func toggleFavoriteTrack() {
        guard canFavoriteTrack else { return }
        // Toggle based on current state
        setFavorite(!isFavoriteTrack)
    }

    @MainActor
    private func toggleAppleMusicFavorite() async {
        let runningApps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music")
        guard !runningApps.isEmpty else { return }

        let script = """
        tell application \"Music\"
            if it is running then
                try
                    set loved of current track to (not loved of current track)
                    return loved of current track
                on error
                    return false
                end try
            else
                return false
            end if
        end tell
        """

        if let result = try? await AppleScriptHelper.execute(script) {
            let loved = result.booleanValue
            self.isFavoriteTrack = loved
            self.forceUpdate()
        }
    }

    func setFavorite(_ favorite: Bool) {
        guard canFavoriteTrack else { return }
        guard let controller = activeController else { return }

        Task { @MainActor in
            await controller.setFavorite(favorite)
            try? await Task.sleep(for: .milliseconds(150))
            await controller.updatePlaybackInfo()
        }
    }

    /// Placeholder dislike function
    func dislikeCurrentTrack() {
        setFavorite(false)
    }

    // MARK: - Lyrics
    /// Set while NitNotch's lyrics mode is open, so lyrics load even with the setting off.
    var lyricsRequested = false

    /// Loads lyrics for the current track now, regardless of the lyrics setting.
    func requestLyrics() {
        lyricsRequested = true
        fetchLyricsIfAvailable(bundleIdentifier: bundleIdentifier, title: songTitle, artist: artistName)
    }

    /// Loads lyrics for the current track again, e.g. after a lyrics setting turns on.
    func refreshLyrics() {
        fetchLyricsIfAvailable(bundleIdentifier: bundleIdentifier, title: songTitle, artist: artistName)
    }

    /// The one lyrics lookup in flight; a new track cancels it so a slow answer can't
    /// land on the wrong song.
    private var lyricsTask: Task<Void, Never>?

    private func fetchLyricsIfAvailable(bundleIdentifier: String?, title: String, artist: String) {
        lyricsTask?.cancel()
        guard Defaults[.enableLyrics] || lyricsRequested || Defaults[.closedLyrics] != .off
                || Defaults[.playerStyle] == .lyrics,
              !title.isEmpty else {
            DispatchQueue.main.async {
                self.isFetchingLyrics = false
                self.currentLyrics = ""
                self.syncedLyrics = []
            }
            return
        }

        let duration = songDuration
        lyricsTask = Task { @MainActor in
            self.isFetchingLyrics = true
            self.currentLyrics = ""
            self.syncedLyrics = []

            // Apple Music's own lyrics first, when it's the player
            if bundleIdentifier?.contains("com.apple.Music") == true,
               let native = try? await AppleScriptHelper.execute(Self.appleMusicLyricsScript)?.stringValue,
               !native.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                guard !Task.isCancelled else { return }
                self.currentLyrics = native.trimmingCharacters(in: .whitespacesAndNewlines)
                self.isFetchingLyrics = false
                return
            }

            let result = await Self.fetchWebLyrics(title: title, artist: artist, duration: duration)
            guard !Task.isCancelled else { return }
            self.currentLyrics = result.plain.isEmpty ? result.synced : result.plain
            self.syncedLyrics = result.synced.isEmpty ? [] : Self.parseLRC(result.synced)
            self.isFetchingLyrics = false
        }
    }

    private static let appleMusicLyricsScript = """
    tell application "Music"
        if player state is playing or player state is paused then
            try
                set l to lyrics of current track
                if l is missing value then return ""
                return l
            on error
                return ""
            end try
        end if
        return ""
    end tell
    """

    /// LRCLIB search URL (no auth). Query items are encoded properly, so names with
    /// "&", "+" or "=" don't break the query.
    static func lyricsSearchURL(title: String, artist: String) -> URL? {
        func normalized(_ string: String) -> String {
            string.folding(options: .diacriticInsensitive, locale: .current)
                .replacingOccurrences(of: "\u{FFFD}", with: "")
        }
        var components = URLComponents(string: "https://lrclib.net/api/search")
        components?.queryItems = [
            URLQueryItem(name: "track_name", value: normalized(title)),
            URLQueryItem(name: "artist_name", value: normalized(artist)),
        ]
        // URLComponents leaves "+" alone, which servers read as a space
        let query = components?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        components?.percentEncodedQuery = query
        return components?.url
    }

    /// Prefers a result with synced lyrics whose length matches the song.
    private static func fetchWebLyrics(title: String, artist: String, duration: Double) async -> (plain: String, synced: String) {
        guard let url = lyricsSearchURL(title: title, artist: artist),
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let results = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              !results.isEmpty
        else { return ("", "") }

        func text(_ result: [String: Any], _ key: String) -> String {
            (result[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
        func distance(_ result: [String: Any]) -> Double {
            guard duration > 0, let length = result["duration"] as? Double else { return .greatestFiniteMagnitude }
            return abs(length - duration)
        }
        let synced = results.filter { !text($0, "syncedLyrics").isEmpty }
        let best = synced.min { distance($0) < distance($1) } ?? results[0]
        return (text(best, "plainLyrics"), text(best, "syncedLyrics"))
    }

    // MARK: - Synced lyrics helpers
    /// Parses LRC: `[mm:ss]`, `[mm:ss.x]`, `[mm:ss.xx]` or `[mm:ss.xxx]`, several stamps per
    /// line allowed. Empty lines stay: they mark instrumental gaps. Metadata tags are skipped.
    static func parseLRC(_ lrc: String) -> [(time: Double, text: String)] {
        let stamp = /\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]/
        var result: [(time: Double, text: String)] = []
        for line in lrc.split(separator: "\n", omittingEmptySubsequences: true) {
            let matches = line.matches(of: stamp)
            guard let last = matches.last else { continue }
            let text = line[last.range.upperBound...].trimmingCharacters(in: .whitespaces)
            for match in matches {
                let minutes = Double(match.output.1) ?? 0
                let seconds = Double(match.output.2) ?? 0
                // The fraction's digits are its precision: .5 is half a second, .05 a twentieth
                let fraction = match.output.3.map { Double("0.\($0)") ?? 0 } ?? 0
                result.append((minutes * 60 + seconds + fraction, text))
            }
        }
        return result.sorted { $0.time < $1.time }
    }

    func lyricLine(at elapsed: Double) -> String {
        guard !syncedLyrics.isEmpty else { return currentLyrics }
        // Binary search for last line with time <= elapsed
        var low = 0
        var high = syncedLyrics.count - 1
        var idx = 0
        while low <= high {
            let mid = (low + high) / 2
            if syncedLyrics[mid].time <= elapsed {
                idx = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return syncedLyrics[idx].text
    }

    private func triggerFlipAnimation() {
        // Cancel any existing animation
        flipWorkItem?.cancel()

        // Create a new animation
        let workItem = DispatchWorkItem { [weak self] in
            self?.isFlipping = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                self?.isFlipping = false
            }
        }

        flipWorkItem = workItem
        DispatchQueue.main.async(execute: workItem)
    }

    private func updateArtwork(_ artworkData: Data) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }

            if let artworkImage = NSImage(data: artworkData) {
                DispatchQueue.main.async { [weak self] in
                    self?.usingAppIconForArtwork = false
                    self?.updateAlbumArt(newAlbumArt: artworkImage)
                }
            }
        }
    }

    /// Catch up after sleep: the adapter may have died and the player moved on.
    func systemDidWake() {
        if let nowPlaying = activeController as? NowPlayingController {
            Task { await nowPlaying.ensureRunning() }
        }
        forceUpdate()
    }

    private func playerQuit(bundleID: String) {
        guard bundleID == bundleIdentifier, isPlaying else { return }
        withAnimation(NitMotion.quick) {
            isPlaying = false
            updateIdleState(state: false)
        }
    }

    private func updateIdleState(state: Bool) {
        if state {
            isPlayerIdle = false
            debounceIdleTask?.cancel()
        } else {
            debounceIdleTask?.cancel()
            debounceIdleTask = Task { @MainActor [weak self] in
                guard let self = self else { return }
                try? await Task.sleep(for: .seconds(Defaults[.waitInterval]))
                withAnimation {
                    self.isPlayerIdle = !self.isPlaying
                }
            }
        }
    }

    private var workItem: DispatchWorkItem?

    func updateAlbumArt(newAlbumArt: NSImage) {
        workItem?.cancel()
        withAnimation(.smooth) {
            self.albumArt = newAlbumArt
            if Defaults[.coloredSpectrogram] {
                self.calculateAverageColor()
            }
        }
        calculateAuraColors()
    }

    /// Small cover, wash texture and colours for the current art; see `CoverRender`.
    @Published private(set) var coverRender: CoverRender?

    func calculateAuraColors() {
        let art = albumArt
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let render = CoverRender.make(from: art) else { return }
            DispatchQueue.main.async {
                // A newer cover may have arrived while this one was rendering
                guard let self, ObjectIdentifier(self.albumArt) == render.source else { return }
                self.coverRender = render
                self.applyColors(from: render, mode: Defaults[.colorMode])
            }
        }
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

    // MARK: - Playback Position Estimation
    public func estimatedPlaybackPosition(at date: Date = Date()) -> TimeInterval {
        guard isPlaying else { return min(elapsedTime, songDuration) }

        let timeDifference = date.timeIntervalSince(timestampDate)
        let estimated = elapsedTime + (timeDifference * playbackRate)
        return min(max(0, estimated), songDuration)
    }

    func calculateAverageColor() {
        albumArt.averageColor { [weak self] color in
            DispatchQueue.main.async {
                withAnimation(.smooth) {
                    self?.avgColor = color ?? .white
                }
            }
        }
    }

    // MARK: - Public Methods for controlling playback
    func playPause() {
        Task {
            await activeController?.togglePlay()
        }
    }

    func play() {
        Task {
            await activeController?.play()
        }
    }

    func pause() {
        Task {
            await activeController?.pause()
        }
    }

    func toggleShuffle() {
        Task {
            await activeController?.toggleShuffle()
        }
    }

    func toggleRepeat() {
        Task {
            await activeController?.toggleRepeat()
        }
    }
    
    func togglePlay() {
        Task {
            await activeController?.togglePlay()
        }
    }

    func nextTrack() {
        Task {
            await activeController?.nextTrack()
        }
    }

    func previousTrack() {
        Task {
            await activeController?.previousTrack()
        }
    }

    func seek(to position: TimeInterval) {
        Task {
            await activeController?.seek(to: position)
        }
    }
    func skip(seconds: TimeInterval) {
        let newPos = min(max(0, elapsedTime + seconds), songDuration)
        seek(to: newPos)
    }
    
    func setVolume(to level: Double) {
        if let controller = activeController {
            Task {
                await controller.setVolume(level)
            }
        }
    }
    func openMusicApp() {
        guard let bundleID = bundleIdentifier else {
            print("Error: appBundleIdentifier is nil")
            return
        }

        let workspace = NSWorkspace.shared
        if let appURL = workspace.urlForApplication(withBundleIdentifier: bundleID) {
            let configuration = NSWorkspace.OpenConfiguration()
            workspace.openApplication(at: appURL, configuration: configuration) { (app, error) in
                if let error = error {
                    print("Failed to launch app with bundle ID: \(bundleID), error: \(error)")
                } else {
                    print("Launched app with bundle ID: \(bundleID)")
                }
            }
        } else {
            print("Failed to find app with bundle ID: \(bundleID)")
        }
    }

    func forceUpdate() {
        // Request immediate update from the active controller
        Task { [weak self] in
            if self?.activeController?.isActive() == true {
                if let youtubeController = self?.activeController as? YouTubeMusicController {
                    await youtubeController.pollPlaybackState()
                } else {
                    await self?.activeController?.updatePlaybackInfo()
                }
            }
        }
    }
    
    
    func syncVolumeFromActiveApp() async {
        // Check if bundle identifier is valid and if the app is actually running
        guard let bundleID = bundleIdentifier, !bundleID.isEmpty,
              NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == bundleID }) else { return }
        
        var script: String?
        if bundleID == "com.apple.Music" {
            script = """
            tell application "Music"
                if it is running then
                    get sound volume
                else
                    return 50
                end if
            end tell
            """
        } else if bundleID == "com.spotify.client" {
            script = """
            tell application "Spotify"
                if it is running then
                    get sound volume
                else
                    return 50
                end if
            end tell
            """
        } else {
            // For unsupported apps, don't sync volume
            return
        }
        
        if let volumeScript = script,
           let result = try? await AppleScriptHelper.execute(volumeScript) {
            let volumeValue = result.int32Value
            let currentVolume = Double(volumeValue) / 100.0
            
            await MainActor.run {
                if abs(currentVolume - self.volume) > 0.01 {
                    self.volume = currentVolume
                }
            }
        }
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
        timestampDate = Date()
        syncedLyrics = lyrics
        if let render = CoverRender.make(from: art) {
            coverRender = render
            coverPalette = CoverPalette.styled(clusters: render.clusters, mode: .cover)
        }
    }
}
#endif

