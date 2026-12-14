//
//  NotchPreview.swift
//  NitNotch
//
//  A small open notch at the top of the Look page, painted with the current song's cover
//  in the chosen colour mode, so a change of colour or motion shows straight away.
//

import Defaults
import SwiftUI

struct NotchPreview: View {
    @ObservedObject private var music = MusicManager.shared
    @Default(.motionIntensity) private var motion
    @Default(.christmasTheme) private var christmasTheme

    var body: some View {
        let palette = music.ink
        let hasSong = !music.songTitle.isEmpty
        ZStack(alignment: .top) {
            // The menu bar the notch hangs from
            Rectangle().fill(.black.opacity(0.85)).frame(height: 10)
            HStack(spacing: 14) {
                Group {
                    if hasSong {
                        Image(nsImage: music.albumArt).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        Image(systemName: "music.note").font(.system(size: 22)).foregroundStyle(palette.secondaryText)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(palette.surface)
                    }
                }
                .frame(width: 62, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(hasSong ? (music.isPlaying ? "Now spinning" : "Paused") : "Preview")
                        .nitLabel(palette.accent)
                    Text(hasSong ? music.songTitle : "Play a song to see its colours here.")
                        .font(NitTheme.titleSerif(hasSong ? 19 : 15))
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(hasSong ? 1 : 2)
                        .fixedSize(horizontal: false, vertical: !hasSong)
                    if hasSong {
                        Text(music.artistName)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.secondaryText)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                PulseBars(isPlaying: music.isPlaying && motion != .minimal, colors: palette.gradient)
                    .frame(width: 26, height: 24)
            }
            .padding(.horizontal, 22)
            .padding(.top, 22)
            .padding(.bottom, 16)
            .frame(width: 360)
            .background {
                ZStack {
                    Color.black
                    if hasSong {
                        LinearGradient(colors: [palette.background.opacity(0.9), .black], startPoint: .bottomLeading, endPoint: .topTrailing)
                    }
                    if FestiveSeason.showsNow(enabled: christmasTheme) { SnowGlobe(settles: false) }
                }
            }
            .clipShape(NotchShape(topCornerRadius: 8, bottomCornerRadius: 22))
            .animation(NitMotion.morph, value: palette)
            .overlay(alignment: .bottom) {
                if FestiveSeason.showsNow(enabled: christmasTheme) {
                    Garland(mood: music.isPlaying ? .music : .idle,
                            colors: music.isPlaying ? Array((palette.gradient + [palette.accent]).prefix(5)) : NitTheme.festiveBulbs)
                        .padding(.horizontal, 20)
                        .offset(y: Garland.height)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the open notch")
    }
}
