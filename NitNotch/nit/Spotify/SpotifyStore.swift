//
//  SpotifyStore.swift
//  NitNotch
//
//  Spotify Web API state for the player: the current track and whether it's in
//  Liked Songs. The track URI comes from the Spotify app itself, so this works with
//  either music source.
//

import Combine
import Foundation

@MainActor
final class SpotifyStore: ObservableObject {
    static let shared = SpotifyStore()

    /// The current track's Spotify URI; does nothing if Spotify isn't open.
    private static let trackIDScript = """
        tell application "Spotify"
            if it is running then return id of current track
        end tell
        """

    /// `spotify:track:…` for the song Spotify is playing, nil for anything else.
    @Published private(set) var trackURI: String?
    @Published private(set) var isLoved = false
    /// Why the last save to Liked Songs failed, in words for a tooltip; nil once one works.
    @Published private(set) var lastFailure: String?
    /// The song after this one in Spotify's queue, when connected.
    @Published private(set) var nextUp: NextTrack?
    /// Connected before "Next up" existed: the sign-in lacks the queue permission.
    @Published private(set) var queueNeedsReconnect = false

    struct NextTrack: Equatable {
        let title: String
        let artist: String
    }

    private var cancellables = Set<AnyCancellable>()

    private init() {}

    func start() {
        let music = MusicManager.shared
        music.$songTitle
            .combineLatest(music.$artistName, music.$bundleIdentifier)
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] _, _, bundle in
                Task { await self?.trackChanged(bundle: bundle) }
            }
            .store(in: &cancellables)

        let auth = SpotifyAuth.shared
        auth.objectWillChange
            .sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &cancellables)
        auth.$isConnected
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in Task { await self?.refreshLoved() } }
            .store(in: &cancellables)
    }

    /// True when the current track can be saved to Liked Songs through the Web API.
    var canLove: Bool { SpotifyAuth.shared.isConnected && trackURI != nil }

    /// Toggles Liked Songs for the current track; returns the new state, or nil on failure.
    func toggleLove() async -> Bool? {
        guard canLove, let uri = trackURI else { return nil }
        let target = !isLoved
        do {
            try await send(target ? "PUT" : "DELETE", path: "/me/library", uri: uri)
            if trackURI == uri { isLoved = target }
            lastFailure = nil
            return target
        } catch {
            lastFailure = Self.describe(error)
            Metrics.shared.failed("spotify", kind: Self.category(error))
            return nil
        }
    }

    nonisolated static func describe(_ error: Error) -> String {
        switch error {
        case SpotifyError.http(401): "Spotify signed you out. Reconnect in Settings → Music."
        case SpotifyError.http(403): "Spotify refused: the app's owner needs Premium, and you must be on its user list."
        case SpotifyError.http(429): "Spotify is rate-limiting; try again in a minute."
        case SpotifyError.http(let code): "Spotify answered \(code)."
        case let error as URLError where error.code == .notConnectedToInternet: "You're offline."
        default: error.localizedDescription
        }
    }

    /// A short, message-free name for a failure, for metrics.
    nonisolated static func category(_ error: Error) -> String {
        switch error {
        case SpotifyError.http(let code): "http\(code)"
        case let error as URLError where error.code == .notConnectedToInternet: "offline"
        case let error as URLError: "url\(error.code.rawValue)"
        default: "other"
        }
    }

    private func trackChanged(bundle: String?) async {
        trackURI = nil
        isLoved = false
        lastFailure = nil
        nextUp = nil
        guard bundle == "com.spotify.client",
              let result = await AppleScriptRunner.run(Self.trackIDScript),
              let uri = result.stringValue, uri.hasPrefix("spotify:track:")
        else { return }
        trackURI = uri
        await refreshLoved()
        await refreshQueue()
    }

    /// The next song in Spotify's queue.
    private func refreshQueue() async {
        guard SpotifyAuth.shared.isConnected, let uri = trackURI else { return }
        do {
            let data = try await send("GET", path: "/me/player/queue", uri: nil)
            guard trackURI == uri else { return }
            nextUp = Self.decodeNextUp(data)
            queueNeedsReconnect = false
        } catch SpotifyError.http(let code) where code == 401 || code == 403 {
            queueNeedsReconnect = true
        } catch {
            // Offline or rate-limited: no "Next up" this time
        }
    }

    nonisolated static func decodeNextUp(_ data: Data) -> NextTrack? {
        struct Artist: Decodable { let name: String }
        struct Item: Decodable { let name: String; let artists: [Artist]? }
        struct Queue: Decodable { let queue: [Item] }
        guard let first = (try? JSONDecoder().decode(Queue.self, from: data))?.queue.first else { return nil }
        return NextTrack(title: first.name, artist: first.artists?.map(\.name).joined(separator: ", ") ?? "")
    }

    private func refreshLoved() async {
        guard SpotifyAuth.shared.isConnected, let uri = trackURI else {
            isLoved = false
            return
        }
        guard let data = try? await send("GET", path: "/me/library/contains", uri: uri),
              let flags = try? JSONDecoder().decode([Bool].self, from: data)
        else { return }
        if trackURI == uri { isLoved = flags.first ?? false }
    }

    @discardableResult
    private func send(_ method: String, path: String, uri: String?, retry: Bool = true) async throws -> Data {
        var components = URLComponents(string: "https://api.spotify.com/v1" + path)!
        if let uri { components.queryItems = [URLQueryItem(name: "uris", value: uri)] }
        var request = URLRequest(url: components.url!)
        request.httpMethod = method
        request.setValue("Bearer \(try await SpotifyAuth.shared.validToken())", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401, retry {
            SpotifyAuth.shared.invalidateToken()
            return try await send(method, path: path, uri: uri, retry: false)
        }
        guard (200..<300).contains(status) else { throw SpotifyError.http(status) }
        return data
    }
}

/// Loves the current track wherever that's possible: Spotify's Liked Songs when
/// connected, otherwise the player's own favourite (Apple Music).
@MainActor
enum TrackLove {
    static var isAvailable: Bool { SpotifyStore.shared.canLove || MusicManager.shared.canFavoriteTrack }

    /// What the heart button says on hover: how to make it work, or why it just failed.
    static var status: String {
        if let failure = SpotifyStore.shared.lastFailure { return failure }
        if isAvailable { return isLoved ? "Remove from Liked Songs" : "Save to Liked Songs" }
        if MusicManager.shared.bundleIdentifier == "com.spotify.client" && !SpotifyAuth.shared.isConnected {
            return "Connect Spotify in Settings → Music to save songs."
        }
        return "This player can't save songs."
    }

    static var isLoved: Bool {
        SpotifyStore.shared.canLove ? SpotifyStore.shared.isLoved : MusicManager.shared.isFavoriteTrack
    }

    /// Returns the new state, or nil when nothing could be loved.
    static func toggle() async -> Bool? {
        if SpotifyStore.shared.canLove { return await SpotifyStore.shared.toggleLove() }
        let music = MusicManager.shared
        guard music.canFavoriteTrack else { return nil }
        let target = !music.isFavoriteTrack
        music.toggleFavoriteTrack()
        return target
    }
}
