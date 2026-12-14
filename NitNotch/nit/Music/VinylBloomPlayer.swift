//
//  VinylBloomPlayer.swift
//  NitNotch
//
//  Expanded Now Playing: the record slides out of its sleeve and turns at 33⅓
//  while playing; the title is set in serif italic; scrub along the waveform.
//

import Defaults
import SwiftUI

struct VinylBloomPlayer: View {
    @EnvironmentObject var vm: NotchViewModel
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject private var spotify = SpotifyStore.shared
    @ObservedObject private var automation = AutomationAccess.shared
    let albumArtNamespace: Namespace.ID

    @Default(.musicControlSlots) private var slotConfig
    @Default(.musicControlSlotLimit) private var slotLimit
    @Default(.enableLyrics) private var enableLyrics
    @Default(.playerOpenCount) private var openCount
    @Default(.playerStyle) private var style
    /// Lyrics mode swaps the title and controls for the words.
    @State private var showLyrics = false
    @Namespace private var glassSpace

    private var palette: CoverPalette { musicManager.coverPalette }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 16) {
                VinylSleeveView(albumArtNamespace: albumArtNamespace)
                    // The cover style has no record beside the sleeve, so the text gets the room
                    .frame(width: style.showsRecord ? Self.sleeve * 1.375 : Self.sleeve, height: Self.sleeve, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) {
                    if showLyrics {
                        LyricsView()
                            .notchReveal(.text)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    } else {
                        titleBlock
                            .notchReveal(.text)
                        Spacer(minLength: 6)
                        if musicManager.songTitle.isEmpty {
                            // Nothing loaded: a way to start, instead of controls with nothing to control
                            openMusicApp
                                .notchReveal(.controls)
                                .transition(.opacity)
                        } else {
                            HStack(alignment: .center, spacing: 14) {
                                WaveformScrubber()
                                controls
                            }
                            .notchReveal(.controls)
                            .transition(.opacity)
                        }
                    }
                }
                .frame(height: Self.sleeve)
                .animation(NitTheme.openSpring, value: showLyrics)
            }
            footer
                .notchReveal(.decoration)
        }
        .buttonStyle(PlainButtonStyle())
        .onAppear {
            if openCount < Self.hintOpens { openCount += 1 }
            // Lyrics style opens on the words when there are any
            showLyrics = style == .lyrics
        }
        .onChange(of: style) { showLyrics = style == .lyrics }
        .animation(NitMotion.morph, value: style)
    }

    /// The app the chosen music source belongs to, to open when nothing is loaded.
    private var musicApp: (name: String, bundleID: String)? {
        switch Defaults[.mediaController] {
        case .spotify: ("Spotify", "com.spotify.client")
        case .appleMusic: ("Music", "com.apple.Music")
        case .nowPlaying:
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") != nil
                ? ("Spotify", "com.spotify.client") : ("Music", "com.apple.Music")
        }
    }

    /// Opens the music app (never presses play).
    @ViewBuilder
    private var openMusicApp: some View {
        if accessBlocked, let app = musicApp {
            Button { AutomationAccess.openSettings() } label: {
                Label("Allow \(app.name) in Settings", systemImage: "lock.open")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .nitGlass(in: Capsule(), tint: nil, fallback: palette.surface)
            }
            .buttonStyle(PressScaleButtonStyle())
            .help("Privacy & Security → Automation: turn \(app.name) off and on again under NitNotch")
        } else if let app = musicApp, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) {
            Button {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            } label: {
                Label("Open \(app.name)", systemImage: "arrow.up.forward.app")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .nitGlass(in: Capsule(), tint: nil, fallback: palette.surface)
            }
            .buttonStyle(PressScaleButtonStyle())
        }
    }

    /// The album sleeve's side; the record peeks out beside it.
    static let sleeve: CGFloat = 112

    /// The gesture hints show for the first few opens, then get out of the way.
    private static let hintOpens = 10

    // MARK: - Title

    private var titleBlock: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                // One size for every song; long titles truncate and show in full on hover
                Text(musicManager.songTitle.isEmpty ? "Nothing playing" : musicManager.songTitle)
                    .font(NitTheme.titleSerif(NitTheme.Size.title))
                    .foregroundStyle(palette.primaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(musicManager.songTitle)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 4)
    }

    /// macOS stopped letting NitNotch read the chosen app (see AutomationAccess).
    private var accessBlocked: Bool {
        guard let app = musicApp, Defaults[.mediaController] != .nowPlaying else { return false }
        return automation.blocked.contains(app.bundleID)
    }

    private var subtitle: String {
        if musicManager.songTitle.isEmpty, accessBlocked, let app = musicApp {
            return "macOS is blocking NitNotch from \(app.name)."
        }
        if musicManager.songTitle.isEmpty { return "Play a song and it shows up here." }
        let parts = [musicManager.artistName, musicManager.album].filter { !$0.isEmpty }
        return parts.joined(separator: " — ")
    }


    // MARK: - Controls

    private var activeSlots: [MusicControlButton] {
        let limit = min(max(slotLimit, MusicControlButton.minSlotCount), MusicControlButton.maxSlotCount)
        return Array(slotConfig.prefix(limit)).filter { $0 != .none }
    }

    private var controls: some View {
        let slots = activeSlots
        return NitGlassGroup(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(Array(slots.enumerated()), id: \.offset) { index, slot in
                    glassed(slot, group: slots[..<index].filter(\.splitsGlass).count)
                }
            }
        }
        .fixedSize()
    }

    /// Neighbouring icon buttons share one body of glass; play and volume stand apart.
    @ViewBuilder
    private func glassed(_ slot: MusicControlButton, group: Int) -> some View {
        if slot.splitsGlass || slot == .none {
            slotView(slot)
        } else {
            slotView(slot)
                .padding(.horizontal, 4)
                .nitGlass(in: Capsule())
                .nitGlassUnion(id: group, in: glassSpace)
        }
    }

    @ViewBuilder
    private func slotView(_ slot: MusicControlButton) -> some View {
        switch slot {
        case .playPause:
            Button { musicManager.togglePlay() } label: {
                Image(systemName: musicManager.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(palette.onAccent)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 40, height: 40)
                    .nitGlass(in: Circle(), tint: palette.accent, fallback: palette.accent)
                    .shadow(color: palette.accent.opacity(0.6), radius: 10)
            }
            .accessibilityLabel(musicManager.isPlaying ? "Pause" : "Play")
        case .previous:
            iconButton("backward.end.fill", label: "Previous") { musicManager.previousTrack() }
        case .next:
            iconButton("forward.end.fill", label: "Next") { musicManager.nextTrack() }
        case .shuffle:
            iconButton("shuffle", label: musicManager.isShuffled ? "Shuffle on" : "Shuffle off", active: musicManager.isShuffled) { musicManager.toggleShuffle() }
        case .repeatMode:
            iconButton(musicManager.repeatMode == .one ? "repeat.1" : "repeat",
                       label: musicManager.repeatMode == .off ? "Repeat off" : musicManager.repeatMode == .one ? "Repeat one" : "Repeat all",
                       active: musicManager.repeatMode != .off) { musicManager.toggleRepeat() }
        case .favorite:
            // Spotify's Liked Songs when connected, else the player's own favourite
            // Not disabled when unavailable: a disabled button can't explain itself on hover
            iconButton(TrackLove.isLoved ? "heart.fill" : "heart", label: TrackLove.isLoved ? "Loved" : "Love", help: TrackLove.status,
                       active: TrackLove.isLoved) {
                guard TrackLove.isAvailable else { return }
                Task { _ = await TrackLove.toggle() }
            }
            .opacity(TrackLove.isAvailable ? 1 : 0.35)
        case .volume:
            VolumeControlView()
        case .goBackward:
            iconButton("gobackward.15", label: "Back 15 seconds") { musicManager.skip(seconds: -15) }
        case .goForward:
            iconButton("goforward.15", label: "Forward 15 seconds") { musicManager.skip(seconds: 15) }
        case .none:
            EmptyView()
        }
    }

    private func iconButton(_ icon: String, label: String, help: String? = nil, active: Bool = false,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(active ? palette.accent : palette.primaryText)
                .frame(width: 22, height: 30)
                .contentShape(Rectangle())
        }
        .help(help ?? label)
        .accessibilityLabel(label)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if enableLyrics && !showLyrics {
                TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                    Text(lyricLine(at: timeline.date))
                        .font(NitTheme.titleSerif(13))
                        .foregroundStyle(palette.primaryText.opacity(0.85))
                        .lineLimit(1)
                }
            } else if !musicManager.album.isEmpty {
                Text("From").nitLabel(palette.secondaryText, size: 8)
                Text(musicManager.album)
                    .font(NitTheme.titleSerif(13))
                    .foregroundStyle(palette.primaryText.opacity(0.85))
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if let next = spotify.nextUp, openCount >= Self.hintOpens {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("Next").nitLabel(palette.secondaryText, size: 8)
                    Text(next.artist.isEmpty ? next.title : "\(next.title) — \(next.artist)")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(maxWidth: 220, alignment: .trailing)
                .transition(.opacity)
            }
            CopyLinkButton(ink: palette.secondaryText, done: palette.accent)
            Button {
                showLyrics.toggle()
            } label: {
                Image(systemName: showLyrics ? "music.note" : "quote.bubble")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(showLyrics ? palette.accent : palette.secondaryText)
                    .frame(width: 24, height: 20)
                    .contentShape(Rectangle())
            }
            .help(showLyrics ? "Back to the player" : "Lyrics")
            .accessibilityLabel(showLyrics ? "Show the player" : "Show lyrics")
            if openCount < Self.hintOpens {
                Text(hints)
                    .font(NitTheme.mono(9))
                    .foregroundStyle(palette.secondaryText.opacity(0.6))
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .padding(.top, 4)
    }

    private var hints: String {
        "⌥ scroll to scrub  ·  drag cover to share"
    }

    private func lyricLine(at date: Date) -> String {
        if musicManager.isFetchingLyrics { return "Loading lyrics…" }
        if !musicManager.syncedLyrics.isEmpty {
            return musicManager.lyricLine(at: musicManager.estimatedPlaybackPosition(at: date))
        }
        // No lyrics: the footer stays quiet rather than announcing it
        let trimmed = musicManager.currentLyrics.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.replacingOccurrences(of: "\n", with: " ")
    }
}

/// The album cover is the sleeve; the record slides out to the right while playing.
struct VinylSleeveView: View {
    @EnvironmentObject var vm: NotchViewModel
    @ObservedObject var musicManager = MusicManager.shared
    let albumArtNamespace: Namespace.ID

    @Default(.playerStyle) private var style
    @State private var recordOut = false
    @State private var swapTask: Task<Void, Never>?
    /// The sleeve on screen. It holds its own cover, so the outgoing sleeve keeps the old art
    /// and the flip waits for the new artwork instead of swapping it in mid-turn.
    @State private var shown: Sleeve?
    @State private var commitTask: Task<Void, Never>?

    private struct Sleeve: Equatable {
        let key: String
        let art: NSImage
    }

    private var trackKey: String { musicManager.songTitle + "\u{1F}" + musicManager.artistName }

    var body: some View {
        GeometryReader { geo in
            let side = geo.size.height
            ZStack(alignment: .leading) {
                if style.showsRecord {
                    VinylRecordView(art: shown?.art ?? musicManager.albumArt, isPlaying: musicManager.isPlaying,
                                    tint: musicManager.coverPalette.background)
                        .frame(width: side * 0.96, height: side * 0.96)
                        .offset(x: recordOut ? side * 0.36 : side * 0.04)
                        .shadow(color: .black.opacity(0.6), radius: 6, x: -2)
                        .transition(.opacity)
                }

                ZStack {
                    if let shown {
                        Button(action: tap) {
                            sleeve(art: shown.art, side: side)
                        }
                        .accessibilityLabel("Album cover, \(musicManager.album.isEmpty ? musicManager.songTitle : musicManager.album)")
                        .accessibilityHint("Opens the music app. Drag it out to share the song.")
                        // Drag the cover out to share: a printed card for image targets, the link for text
                        .onDrag { ShareCardStore.shared.itemProvider() }
                        // A new song: the old sleeve drops away and the new one flips in
                        .id(shown.key)
                        .transition(NitMotion.reduceMotion ? .opacity : .asymmetric(
                            insertion: .modifier(active: SleeveFlip(angle: -90), identity: SleeveFlip(angle: 0)),
                            removal: .offset(y: 24).combined(with: .opacity)
                        ))
                    }
                }
                .frame(width: side, height: side)
                // Shadow on the still container: on the turning sleeve it re-renders every frame
                .shadow(color: .black.opacity(0.5), radius: 8, x: 4)
                // On the container, not the sleeves: two sleeves share it mid-flip
                .matchedGeometryEffect(id: "albumArt", in: albumArtNamespace)
            }
        }
        .onAppear {
            shown = Sleeve(key: trackKey, art: currentArt)
            updateRecord(animated: true)
        }
        .onDisappear { commitTask?.cancel() }
        .onChange(of: musicManager.isPlaying) { updateRecord(animated: true) }
        .onChange(of: trackKey) { trackChanged() }
        // The prepared small cover lands after the decode, with the new colours
        .onChange(of: musicManager.coverRender?.source) { artChanged() }
    }

    private func sleeve(art: NSImage, side: CGFloat) -> some View {
        Image(nsImage: art)
            .resizable()
            .aspectRatio(1, contentMode: .fill)
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6).stroke(.white.opacity(0.08), lineWidth: 1)
            }
    }

    /// The 256 px copy when it matches the current art; the full cover until it's ready.
    private var currentArt: NSImage {
        if let render = musicManager.coverRender, render.source == ObjectIdentifier(musicManager.albumArt) {
            return render.thumbnail
        }
        return musicManager.albumArt
    }

    /// A new track: the record tucks in now, the sleeve flips once its artwork has arrived
    /// (it's decoded off the main thread, after the title), or after a short wait.
    private func trackChanged() {
        swapRecord()
        commitTask?.cancel()
        commitTask = Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            commitSleeve()
        }
    }

    private func artChanged() {
        if shown?.key != trackKey {
            // Waiting to flip: go as soon as the real cover is in, not the app-icon stand-in
            guard !musicManager.usingAppIconForArtwork else { return }
            commitTask?.cancel()
            commitSleeve()
        } else {
            // Late or corrected art for the same song: swap it in place, no flip
            withAnimation(.smooth) { shown = Sleeve(key: trackKey, art: currentArt) }
        }
    }

    private func commitSleeve() {
        let next = Sleeve(key: trackKey, art: currentArt)
        guard next != shown else { return }
        withAnimation(NitTheme.openSpring) { shown = next }
    }

    /// The record tucks back into the sleeve, then slides out again for the new song.
    private func swapRecord() {
        swapTask?.cancel()
        withAnimation(.easeIn(duration: 0.22)) { recordOut = false }
        swapTask = Task {
            try? await Task.sleep(for: .milliseconds(420))
            guard !Task.isCancelled else { return }
            updateRecord(animated: false)
        }
    }

    private func updateRecord(animated: Bool) {
        // Slide out a beat after the notch opens so the motion reads as a second gesture
        withAnimation(NitTheme.openSpring.delay(animated ? 0.12 : 0)) {
            recordOut = musicManager.isPlaying
        }
    }

    /// Click opens the player app; ⇧-click loves the track where the source supports it.
    private func tap() {
        if NSEvent.modifierFlags.contains(.shift), TrackLove.isAvailable {
            Task { _ = await TrackLove.toggle() }
        } else {
            musicManager.openMusicApp()
        }
    }
}

/// Turns the sleeve on its vertical axis like a record pulled from a crate.
private struct SleeveFlip: ViewModifier {
    let angle: Double

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
            .opacity(abs(angle) > 80 ? 0 : 1)
    }
}

private extension MusicControlButton {
    /// Play and volume get their own glass, so they end a run of icon buttons.
    var splitsGlass: Bool { self == .playPause || self == .volume }
}

/// Copies the playing song's link (Spotify's page, else a search for it), ready to paste
/// into a chat. A tick confirms it for a moment.
private struct CopyLinkButton: View {
    let ink: Color
    let done: Color
    @State private var copied = false
    @State private var reset: Task<Void, Never>?

    var body: some View {
        Button(action: copy) {
            Image(systemName: copied ? "checkmark" : "link")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(copied ? done : ink)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 24, height: 20)
                .contentShape(Rectangle())
        }
        .help(copied ? "Link copied" : "Copy the song's link")
        .accessibilityLabel(copied ? "Link copied" : "Copy song link")
    }

    private func copy() {
        guard let link = ShareCardStore.shared.link else { return }
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(link.absoluteString, forType: .string)
        withAnimation(NitMotion.quick) { copied = true }
        reset?.cancel()
        reset = Task {
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            withAnimation(NitMotion.quick) { copied = false }
        }
    }
}
