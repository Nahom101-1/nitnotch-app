//
//  SpotifyAuth.swift
//  NitNotch
//
//  Signs in to Spotify with Authorization Code + PKCE: no client secret, the user's
//  own client ID from Settings, redirect nitnotch://spotify-callback. The refresh
//  token lives in the keychain; access tokens only in memory.
//

import AppKit
import AuthenticationServices
import CryptoKit
import Defaults
import Foundation

enum SpotifyError: LocalizedError {
    case noClientID
    case notConnected
    case badCallback
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .noClientID: "Add your Spotify client ID first."
        case .notConnected: "Spotify isn't connected."
        case .badCallback: "Spotify didn't send back a sign-in code."
        case .http(let status): "Spotify answered with error \(status)."
        }
    }
}

@MainActor
final class SpotifyAuth: NSObject, ObservableObject {
    static let shared = SpotifyAuth()

    static let redirectURI = "nitnotch://spotify-callback"
    /// Liked Songs, plus reading the queue for "Next up".
    static let scopes = "user-library-read user-library-modify user-read-playback-state user-read-currently-playing"
    private static let service = "com.nahom101.nitnotch.spotify"
    private static let refreshAccount = "refreshToken"

    @Published private(set) var isConnected: Bool
    @Published private(set) var isConnecting = false
    @Published private(set) var lastError: String?

    private var accessToken: String?
    private var expiry = Date.distantPast
    private var refreshTask: Task<String, Error>?
    private var session: ASWebAuthenticationSession?

    private override init() {
        // Reading the keychain can show a permission prompt and blocks until it's answered,
        // so launch only looks at a flag; the token is read off the main thread when needed
        isConnected = Defaults[.spotifyConnected]
        super.init()
    }

    private func setConnected(_ connected: Bool) {
        isConnected = connected
        Defaults[.spotifyConnected] = connected
    }

    private var clientID: String {
        Defaults[.spotifyClientID].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Sign in and out

    func connect() {
        let clientID = clientID
        guard !clientID.isEmpty else { lastError = SpotifyError.noClientID.errorDescription; return }

        let verifier = Self.randomString(bytes: 48)
        let challenge = Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
        let state = Self.randomString(bytes: 16)

        var components = URLComponents(string: "https://accounts.spotify.com/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "scope", value: Self.scopes),
        ]

        let session = ASWebAuthenticationSession(url: components.url!, callbackURLScheme: "nitnotch") { [weak self] url, error in
            Task { @MainActor in
                await self?.finish(callback: url, error: error, verifier: verifier, state: state, clientID: clientID)
            }
        }
        session.presentationContextProvider = self
        lastError = nil
        isConnecting = true
        self.session = session
        session.start()
    }

    func disconnect() {
        Task.detached { await Keychain.delete(account: Self.refreshAccount, service: Self.service) }
        accessToken = nil
        expiry = .distantPast
        setConnected(false)
    }

    private func finish(callback: URL?, error: Error?, verifier: String, state: String, clientID: String) async {
        defer {
            isConnecting = false
            session = nil
        }
        if let error {
            // Closing the sign-in sheet isn't an error worth showing
            if (error as? ASWebAuthenticationSessionError)?.code != .canceledLogin {
                lastError = error.localizedDescription
            }
            return
        }
        guard let callback,
              let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems,
              items.first(where: { $0.name == "state" })?.value == state,
              let code = items.first(where: { $0.name == "code" })?.value
        else {
            lastError = SpotifyError.badCallback.errorDescription
            return
        }
        do {
            try await requestToken([
                "grant_type": "authorization_code",
                "code": code,
                "redirect_uri": Self.redirectURI,
                "client_id": clientID,
                "code_verifier": verifier,
            ])
            setConnected(true)
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// The redirect normally goes straight back to the sign-in session; anything that
    /// still arrives through the app's URL handler is swallowed here.
    @discardableResult
    func handle(url: URL) -> Bool {
        url.scheme == "nitnotch" && url.host == "spotify-callback"
    }

    // MARK: - Tokens

    /// A usable access token, refreshed when it has run out. One refresh at a time.
    func validToken() async throws -> String {
        if let accessToken, expiry > Date().addingTimeInterval(30) { return accessToken }
        if let refreshTask { return try await refreshTask.value }
        let task = Task {
            let refresh = await Task.detached {
                await Keychain.read(account: Self.refreshAccount, service: Self.service)
            }.value
            guard let refresh else {
                self.setConnected(false)
                throw SpotifyError.notConnected
            }
            return try await self.requestToken([
                "grant_type": "refresh_token",
                "refresh_token": refresh,
                "client_id": self.clientID,
            ])
        }
        refreshTask = task
        defer { refreshTask = nil }
        return try await task.value
    }

    /// Forget the access token after a 401 so the next call refreshes.
    func invalidateToken() {
        accessToken = nil
    }

    private struct TokenResponse: Decodable {
        let access_token: String
        let expires_in: Int
        let refresh_token: String?
    }

    @discardableResult
    private func requestToken(_ form: [String: String]) async throws -> String {
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(Self.formEncode(form).utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            // A revoked or expired refresh token: sign out so Settings offers Connect again
            if status == 400, form["grant_type"] == "refresh_token" { disconnect() }
            throw SpotifyError.http(status)
        }
        let token = try JSONDecoder().decode(TokenResponse.self, from: data)
        accessToken = token.access_token
        expiry = Date().addingTimeInterval(TimeInterval(token.expires_in))
        if let refresh = token.refresh_token {
            await Task.detached { await Keychain.write(refresh, account: Self.refreshAccount, service: Self.service) }.value
        }
        return token.access_token
    }

    // MARK: - Helpers

    private static func randomString(bytes: Int) -> String {
        var buffer = [UInt8](repeating: 0, count: bytes)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes, &buffer)
        return base64URL(Data(buffer))
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func formEncode(_ form: [String: String]) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return form.map { key, value in
            "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value)"
        }
        .joined(separator: "&")
    }
}

extension SpotifyAuth: ASWebAuthenticationPresentationContextProviding {
    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated { NSApp.keyWindow ?? NSApp.windows.first ?? ASPresentationAnchor() }
    }
}
