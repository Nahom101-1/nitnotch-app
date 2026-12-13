//
//  MusicControllerSelectionView.swift
//  NitNotch
//
//  Onboarding: where the music comes from. Now Playing follows any app; Spotify and
//  Apple Music can be talked to directly (favourites, volume).
//

import Defaults
import SwiftUI

struct MusicControllerSelectionView: View {
    let onContinue: () -> Void
    @State private var choice = Defaults[.mediaController]

    /// Now Playing only where this macOS lets NitNotch read it.
    private var sources: [MediaControllerType] {
        MediaControllerType.allCases.filter { $0 != .nowPlaying || !MusicManager.shared.isNowPlayingDeprecated }
    }

    var body: some View {
        OnboardingPage(eyebrow: "Music", title: "Where does your music play?",
                       message: "Now Playing follows any app, browsers included. Pick one app to talk to it directly.",
                       action: "Continue") {
            Defaults[.mediaController] = choice
            NotificationCenter.default.post(name: .mediaControllerChanged, object: nil)
            onContinue()
        } content: {
            VStack(spacing: NitTheme.Space.s) {
                ForEach(sources) { source in
                    SourceRow(source: source, chosen: choice == source)
                        .onTapGesture { choice = source }
                }
            }
        }
    }
}

/// One music source: a radio dot, its name and what it does.
private struct SourceRow: View {
    let source: MediaControllerType
    let chosen: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: NitTheme.Radius.medium, style: .continuous)
        HStack(alignment: .top, spacing: NitTheme.Space.m) {
            Image(systemName: chosen ? "largecircle.fill.circle" : "circle")
                .font(.system(size: 15))
                .foregroundStyle(chosen ? NitTheme.coral : NitTheme.moon.opacity(0.35))
            VStack(alignment: .leading, spacing: 2) {
                Text(source.rawValue)
                    .font(.system(size: NitTheme.Size.body, weight: .semibold))
                    .foregroundStyle(NitTheme.moon)
                Text(source.description)
                    .font(.system(size: 11))
                    .foregroundStyle(NitTheme.moon.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(NitTheme.Space.m)
        .background(shape.fill(Color.white.opacity(chosen ? 0.08 : 0.04)))
        .overlay(shape.strokeBorder(chosen ? NitTheme.coral.opacity(0.6) : .clear, lineWidth: 1))
        .contentShape(shape)
        .animation(NitMotion.quick, value: chosen)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
    }
}

extension MediaControllerType {
    var description: String {
        switch self {
        case .nowPlaying: "Follows whatever is playing, in any app or browser."
        case .spotify: "Talks to the Spotify app directly."
        case .appleMusic: "Talks to the Music app directly, favourites included."
        }
    }
}
