//
//  MusicControllerSelectionView.swift
//  NitNotch
//
//  Created by Alexander on 2025-06-23.
//

import SwiftUI
import Defaults


struct MusicControllerSelectionView: View {
    let onContinue: () -> Void

    @Default(.mediaController) var mediaController
    
    private var availableMediaControllers: [MediaControllerType] {
        if MusicManager.shared.isNowPlayingDeprecated {
            return MediaControllerType.allCases.filter { $0 != .nowPlaying }
        } else {
            return MediaControllerType.allCases
        }
    }
    
    @State private var selectedMediaController: MediaControllerType = Defaults[.mediaController]
    
    var body: some View {
        OnboardingPage(
            eyebrow: "Music",
            title: "Where does your music play?",
            message: "Now Playing follows any app, browsers included. Pick one app to talk to it directly.",
            action: "Continue",
            onAction: {
                mediaController = selectedMediaController
                NotificationCenter.default.post(name: .mediaControllerChanged, object: nil)
                onContinue()
            }
        ) {
            VStack(spacing: NitTheme.Space.s) {
                ForEach(availableMediaControllers) { controller in
                    ControllerOptionView(controller: controller, isSelected: selectedMediaController == controller)
                        .onTapGesture { selectedMediaController = controller }
                }
            }
        }
    }
}

struct ControllerOptionView: View {
    let controller: MediaControllerType
    let isSelected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: NitTheme.Space.m) {
            Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                .font(.system(size: 15))
                .foregroundStyle(isSelected ? NitTheme.coral : NitTheme.moon.opacity(0.35))
            VStack(alignment: .leading, spacing: 2) {
                Text(controller.rawValue)
                    .font(.system(size: NitTheme.Size.body, weight: .semibold))
                    .foregroundStyle(NitTheme.moon)
                Text(controller.description)
                    .font(.system(size: 11))
                    .foregroundStyle(NitTheme.moon.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
                if controller == .youtubeMusic, let url = URL(string: "https://github.com/pear-devs/pear-desktop") {
                    Link("Needs pear-desktop", destination: url)
                        .font(.system(size: 11))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(NitTheme.Space.m)
        .background(
            RoundedRectangle(cornerRadius: NitTheme.Radius.medium, style: .continuous)
                .fill(Color.white.opacity(isSelected ? 0.08 : 0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: NitTheme.Radius.medium, style: .continuous)
                .strokeBorder(isSelected ? NitTheme.coral.opacity(0.6) : .clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .animation(NitMotion.quick, value: isSelected)
    }
}

extension MediaControllerType {
    var description: String {
        switch self {
        case .nowPlaying:
            return "Follows whatever is playing, in any app or browser."
        case .spotify:
            return "Connects directly to the Spotify app."
        case .appleMusic:
            return "Connects directly to the Apple Music app."
        case .youtubeMusic:
            return "Through a desktop client with its API plugin on."
        }
    }
}

#Preview {
    MusicControllerSelectionView(onContinue: {})
        .frame(width: 420, height: 600)
        .background(NitTheme.ink)
        .preferredColorScheme(.dark)
}
