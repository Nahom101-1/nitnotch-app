//
//  MusicSettings.swift
//  NitNotch
//

import Defaults
import SwiftUI

struct MusicSettings: View {
    @ObservedObject var coordinator = NotchCoordinator.shared
    @Default(.mediaController) var mediaController
    @Default(.closedLyrics) var closedLyrics
    @Default(.waitInterval) var waitInterval
    @Default(.hideNotchOption) var hideNotchOption
    @Default(.playerStyle) var playerStyle
    @Default(.closedNowPlaying) var closedNowPlaying

    var body: some View {
        SettingsPage(title: "Music", symbol: "music.note",
                     subtitle: "The player, lyrics, gestures and Spotify.", tint: .pink) {
            Section {
                Picker("Player", selection: $playerStyle) {
                    ForEach(PlayerStyle.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .onChange(of: playerStyle) {
                    if playerStyle == .lyrics { MusicManager.shared.refreshLyrics() }
                }
            } footer: {
                Text(playerStyleFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Music source", selection: $mediaController) {
                    ForEach(availableMediaControllers) { controller in
                        Text(controller.rawValue).tag(controller)
                    }
                }
                .onChange(of: mediaController) {
                    NotificationCenter.default.post(name: .mediaControllerChanged, object: nil)
                }
                Picker("Closed notch shows", selection: $closedNowPlaying.animation(NitMotion.morph)) {
                    ForEach(ClosedNowPlaying.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            } footer: {
                if MusicManager.shared.isNowPlayingDeprecated {
                    HStack(spacing: 4) {
                        Text("YouTube Music needs this app installed:")
                        Link("pear-desktop", destination: URL(string: "https://github.com/pear-devs/pear-desktop")!)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                } else {
                    Text("Now Playing works with every media app.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Picker("On the closed notch", selection: $closedLyrics) {
                    ForEach(ClosedLyricsPlacement.allCases, id: \.self) { placement in
                        Text(placement.label).tag(placement)
                    }
                }
                .onChange(of: closedLyrics) {
                    if closedLyrics != .off { MusicManager.shared.refreshLyrics() }
                }
                Defaults.Toggle("Lyric line in the open player", key: .enableLyrics)
            } header: {
                Text("Lyrics")
            } footer: {
                Text("The closed notch shows synced lyrics only; songs without them keep the spinning record.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Defaults.Toggle("Gestures on the closed notch", key: .musicGestures)
                Defaults.Toggle("Show the new title when the song changes", key: .trackChangeFlash)
                Defaults.Toggle("Quiet during calls", key: .quietDuringCalls)
            } header: {
                Text("While you listen")
            } footer: {
                Text("Two-finger swipe skips tracks, ⌥ + scroll changes the volume, long-press loves the song. Quiet during calls holds the new-title flash while an app uses the microphone.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            SpotifySection()

            MoreOptions("music") {
                Section {
                    MusicSlotConfigurationView()
                } header: {
                    Text("Player buttons")
                } footer: {
                    Text("Drag controls into the player. Volume expands when active.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section("Behaviour") {
                    Stepper(value: $waitInterval, in: 0...10, step: 1) {
                        HStack {
                            Text("Keep the player after pausing")
                            Spacer()
                            Text("\(waitInterval, specifier: "%.0f") s")
                                .foregroundStyle(.secondary)
                        }
                    }
                    Picker("In full screen", selection: $hideNotchOption) {
                        Text("Hide for all apps").tag(HideNotchOption.always)
                        Text("Hide for the media app only").tag(HideNotchOption.nowPlayingOnly)
                        Text("Never hide").tag(HideNotchOption.never)
                    }
                }
            }
        }
    }

    private var playerStyleFooter: String {
        switch playerStyle {
        case .vinyl: "The record slides out of its sleeve and spins while the song plays."
        case .cover: "Just the cover, with more room for the title."
        case .lyrics: "Opens on the lyrics; the Player button switches back."
        }
    }

    /// Only the sources this macOS version supports.
    private var availableMediaControllers: [MediaControllerType] {
        if MusicManager.shared.isNowPlayingDeprecated {
            return MediaControllerType.allCases.filter { $0 != .nowPlaying }
        }
        return MediaControllerType.allCases
    }
}

/// Connect your own Spotify app, so the heart and long-press save to Liked Songs.
private struct SpotifySection: View {
    @ObservedObject var auth = SpotifyAuth.shared
    @ObservedObject var store = SpotifyStore.shared
    @Default(.spotifyClientID) var clientID

    private var hasClientID: Bool { !clientID.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        Section {
            if auth.isConnected {
                HStack {
                    Label("Connected", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Spacer()
                    Button("Disconnect") { auth.disconnect() }
                        .nitGlassButton()
                }
                if store.queueNeedsReconnect {
                    HStack {
                        Text("Reconnect to see what's next in the player.")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Reconnect") {
                            auth.disconnect()
                            auth.connect()
                        }
                        .nitGlassButton(prominent: true)
                    }
                }
            } else {
                TextField("Client ID", text: $clientID, prompt: Text("From developer.spotify.com"))
                HStack {
                    Spacer()
                    Button {
                        auth.connect()
                    } label: {
                        if auth.isConnecting {
                            ProgressView().controlSize(.small)
                        } else {
                            Text("Connect Spotify")
                        }
                    }
                    .nitGlassButton(prominent: true)
                    .disabled(!hasClientID || auth.isConnecting)
                }
            }
            if let error = auth.lastError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        } header: {
            Text("Spotify")
        } footer: {
            Text("Saves loved songs to your Liked Songs. Your Spotify app needs the redirect URI **\(SpotifyAuth.redirectURI)**.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
    }
}
