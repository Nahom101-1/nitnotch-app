//
//  LyricSelfie.swift
//  NitNotch
//
//  A photo with the song in it. In the mirror, the shutter counts down 3-2-1, takes a
//  photo and lays it out as a card: you (mirrored, as you saw yourself), the lyric that
//  was playing, the song, in the album's colours. The card lands in the Tray.
//

import SwiftUI

@MainActor
final class LyricSelfie: ObservableObject {
    static let shared = LyricSelfie()

    /// 3, 2, 1 while counting down.
    @Published private(set) var countdown: Int?
    /// True for a moment as the photo is taken.
    @Published private(set) var flash = false
    /// A word afterwards ("In the Tray").
    @Published private(set) var notice: String?

    private var task: Task<Void, Never>?

    var isBusy: Bool { task != nil }

    func shoot() {
        guard task == nil else { return }
        task = Task { [weak self] in
            await self?.run()
            self?.task = nil
        }
    }

    private func run() async {
        for n in [3, 2, 1] {
            withAnimation(NitMotion.quick) { countdown = n }
            try? await Task.sleep(for: .seconds(1))
        }
        withAnimation(NitMotion.quick) { countdown = nil }
        // What was playing at the shutter, not after the photo is processed
        let music = MusicManager.shared
        let active = music.isMusicActive
        let song = SelfieCard.Song(title: active ? music.songTitle : "", artist: active ? music.artistName : "",
                                   lyric: active ? Self.line(music) : "",
                                   cover: active && !music.usingAppIconForArtwork ? music.albumArt : nil,
                                   grade: active ? music.auraColors.map(Color.init(nsColor:)) : [],
                                   palette: music.coverPalette)
        flash = true
        let photo = await WebcamManager.shared.capturePhoto()
        withAnimation(.easeOut(duration: 0.4)) { flash = false }
        guard let photo else {
            say("Couldn't take the photo")
            return
        }
        guard let png = SelfieCard.render(photo: photo, song: song),
              let item = await Self.trayItem(png) else {
            say("Couldn't save the photo")
            return
        }
        ShelfStateViewModel.shared.hold(item)
        Metrics.shared.count(.selfiesTaken)
        say("In the Tray")
    }

    /// The lyric being sung, or nothing when the lyrics aren't timed (a whole song's text).
    private static func line(_ music: MusicManager) -> String {
        guard !music.syncedLyrics.isEmpty else { return "" }
        let text = music.lyricLine(at: music.estimatedPlaybackPosition()).trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? "" : text
    }

    private static func trayItem(_ png: Data) async -> ShelfItem? {
        let name = "NitNotch \(Date().formatted(.dateTime.year().month().day().hour().minute())).png"
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: ".")
        guard let file = await TemporaryFileStorageService.shared.createTempFile(for: .data(png, suggestedName: name)),
              let bookmark = try? Bookmark(url: file) else { return nil }
        return ShelfItem(kind: .file(bookmark: bookmark.data), isTemporary: true, source: .dropped)
    }

    private func say(_ text: String) {
        withAnimation(NitMotion.quick) { notice = text }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation(NitMotion.quick) { if notice == text { notice = nil } }
        }
    }
}

/// The card, drawn at 1080 × 1350 (a portrait post): the photo, graded in the album's
/// colours, the lyric over it like a caption, the cover with its record in the corner,
/// and the song along the bottom.
struct SelfieCard: View {
    struct Song {
        var title: String
        var artist: String
        var lyric: String
        var cover: NSImage?
        /// The cover's main colours, for the colour grade; empty for none.
        var grade: [Color]
        var palette: CoverPalette
    }

    let photo: CGImage
    let song: Song

    static let size = CGSize(width: 1080, height: 1350)
    private static let stripHeight: CGFloat = 150

    static func render(photo: CGImage, song: Song) -> Data? {
        let renderer = ImageRenderer(content: SelfieCard(photo: photo, song: song)
            .environment(\.colorScheme, .dark))
        renderer.scale = 1
        guard let image = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }

    var body: some View {
        let ink = song.palette
        let photoHeight = Self.size.height - Self.stripHeight
        VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                Image(decorative: photo, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .scaleEffect(x: -1, y: 1)
                    .frame(width: Self.size.width, height: photoHeight)
                    .clipped()
                // The album's colours laid over the photo, softly
                if song.grade.count > 1 {
                    LinearGradient(colors: song.grade, startPoint: .topLeading, endPoint: .bottomTrailing)
                        .blendMode(.softLight)
                        .opacity(0.75)
                }
                // A scrim so the lyric reads on any photo
                LinearGradient(colors: [.clear, ink.background.opacity(0.55), ink.background.opacity(0.92)],
                               startPoint: UnitPoint(x: 0.5, y: 0.45), endPoint: .bottom)
                if !song.lyric.isEmpty {
                    Text(song.lyric)
                        .font(NitTheme.titleSerif(76))
                        .foregroundStyle(.white)
                        .lineLimit(3)
                        .minimumScaleFactor(0.55)
                        .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
                        .padding(.horizontal, 64)
                        .padding(.bottom, 56)
                }
            }
            .frame(width: Self.size.width, height: photoHeight)
            .overlay(alignment: .topTrailing) {
                if let cover = song.cover { sleeve(cover) }
            }
            HStack(spacing: 20) {
                if !song.title.isEmpty {
                    Text([song.title, song.artist].filter { !$0.isEmpty }.joined(separator: " — "))
                        .font(NitTheme.mono(28, medium: true))
                        .foregroundStyle(ink.primaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Text("NitNotch")
                    .font(NitTheme.mono(22, medium: true))
                    .foregroundStyle(ink.secondaryText.opacity(0.8))
            }
            .padding(.horizontal, 64)
            .frame(width: Self.size.width, height: Self.stripHeight)
            .background(ink.background)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color.black)
    }

    /// The cover with its record sliding out to the left, tilted like a sticker.
    private func sleeve(_ cover: NSImage) -> some View {
        ZStack {
            // The record
            ZStack {
                Circle().fill(Color(white: 0.05))
                ForEach(0..<6) { i in
                    Circle().stroke(Color.white.opacity(0.06), lineWidth: 1.5).padding(CGFloat(16 + i * 14))
                }
                Image(nsImage: cover)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 84, height: 84)
                    .clipShape(Circle())
            }
            .frame(width: 236, height: 236)
            .offset(x: -96)
            // The sleeve
            Image(nsImage: cover)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 250, height: 250)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
        .rotationEffect(.degrees(6))
        .padding(.top, 70)
        .padding(.trailing, 64)
    }
}
