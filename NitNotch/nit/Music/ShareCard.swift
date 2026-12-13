//
//  ShareCard.swift
//  NitNotch
//
//  Drag the sleeve out of the notch to share the song: apps that take images
//  get a printed ticket card, text fields get the track link.
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The card itself: a paper ticket with the cover, printed in the cover's colours.
struct ShareCardView: View {
    let art: NSImage
    let title: String
    let artist: String
    let palette: CoverPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Now spinning")
                Spacer()
                Text(Date.now.formatted(.dateTime.day().month(.abbreviated).year()))
            }
            .font(NitTheme.mono(9, medium: true))
            .textCase(.uppercase)
            .tracking(1.5)
            .foregroundStyle(palette.accent)
            .padding(.bottom, 10)

            Image(nsImage: art)
                .resizable()
                .aspectRatio(1, contentMode: .fill)
                .frame(width: 276, height: 276)
                .clipShape(RoundedRectangle(cornerRadius: 6))

            Text(title)
                .font(NitTheme.titleSerif(30))
                .foregroundStyle(palette.primaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .padding(.top, 14)
            Text(artist)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(palette.secondaryText)
                .lineLimit(1)

            Rectangle()
                .fill(palette.surface)
                .frame(height: 1)
                .padding(.vertical, 12)
            HStack {
                Text("NitNotch")
                    .font(NitTheme.titleSerif(14))
                Spacer()
                Text("33⅓ rpm")
                    .font(NitTheme.mono(9))
            }
            .foregroundStyle(palette.secondaryText)
        }
        .padding(22)
        .frame(width: 320)
        .background(
            LinearGradient(colors: [palette.background, .black], startPoint: .top, endPoint: .bottom)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

/// Hands a drag its card and link synchronously: the card is rendered once per track,
/// the link comes from state SpotifyStore already holds.
@MainActor
final class ShareCardStore: ObservableObject {
    static let shared = ShareCardStore()

    private var cardFile: (key: String, url: URL)?

    private init() {}

    func itemProvider() -> NSItemProvider {
        let provider = NSItemProvider()
        if let file = cardURL() {
            provider.registerFileRepresentation(forTypeIdentifier: UTType.png.identifier, fileOptions: [], visibility: .all) { completion in
                completion(file, false, nil)
                return nil
            }
        }
        if let link {
            provider.registerObject(link as NSURL, visibility: .all)
        }
        provider.suggestedName = MusicManager.shared.songTitle
        return provider
    }

    /// Renders (once per track) the ticket card to a PNG in the temp directory.
    private func cardURL() -> URL? {
        let music = MusicManager.shared
        let key = music.songTitle + "\u{1F}" + music.artistName
        if let cardFile, cardFile.key == key, FileManager.default.fileExists(atPath: cardFile.url.path) {
            return cardFile.url
        }
        let renderer = ImageRenderer(content: ShareCardView(
            art: music.albumArt, title: music.songTitle, artist: music.artistName, palette: music.coverPalette
        ))
        renderer.scale = 2
        guard let cgImage = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:])
        else { return nil }
        let name = (music.songTitle.isEmpty ? "Now playing" : music.songTitle)
            .replacingOccurrences(of: "/", with: "-")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ShareCards", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(name).png")
        guard (try? png.write(to: url)) != nil else { return nil }
        cardFile = (key, url)
        return url
    }

    /// The track's link: Spotify's own page when SpotifyStore knows the track, else a search.
    private var link: URL? {
        let music = MusicManager.shared
        guard !music.songTitle.isEmpty else { return nil }
        if let uri = SpotifyStore.shared.trackURI {
            // spotify:track:ID → shareable web link
            return URL(string: "https://open.spotify.com/track/" + uri.dropFirst("spotify:track:".count))
        }
        let appleMusic = music.bundleIdentifier == "com.apple.Music"
        var components = URLComponents(string: appleMusic ? "https://music.apple.com/search" : "https://www.google.com/search")
        components?.queryItems = [URLQueryItem(name: appleMusic ? "term" : "q", value: "\(music.songTitle) \(music.artistName)")]
        return components?.url
    }
}
