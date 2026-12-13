//
//  WebsiteRenders.swift
//  NitNotchTests
//
//  Renders NitNotch's real views with made-up songs and drawn covers into site/img/real/,
//  for the website. Skipped unless asked for:
//
//    TEST_RUNNER_RENDER_SITE=1 xcodebuild test -project NitNotch.xcodeproj -scheme NitNotch \
//      -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO -only-testing:NitNotchTests/WebsiteRenders
//
//  It never writes to the Tray, the saved timer or anything else the app keeps.
//

import SwiftUI
import XCTest
@testable import NitNotch

@MainActor
final class WebsiteRenders: XCTestCase {
    private var output: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("site/img/real", isDirectory: true)
    }

    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["RENDER_SITE"] == "1", "set RENDER_SITE=1 to render")
        NitTheme.registerFonts()
        NitGlass.flat = true
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    }

    // MARK: - Covers (drawn, so no one's artwork is used)

    private func cover(_ top: NSColor, _ bottom: NSColor, sun: NSColor, stripes: NSColor) -> NSImage {
        let side = 600
        let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [bottom.cgColor, top.cgColor] as CFArray,
                                  locations: [0, 1])!
        ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: side), options: [])
        ctx.setFillColor(sun.cgColor)
        ctx.fillEllipse(in: CGRect(x: 170, y: 250, width: 260, height: 260))
        ctx.setFillColor(stripes.cgColor)
        for i in 0..<6 { ctx.fill(CGRect(x: 0, y: 90 + i * 34, width: side, height: 14 - i)) }
        return NSImage(cgImage: ctx.makeImage()!, size: NSSize(width: side, height: side))
    }

    private var velvetHours: NSImage {
        cover(NSColor(srgbRed: 0.98, green: 0.42, blue: 0.35, alpha: 1), NSColor(srgbRed: 0.28, green: 0.07, blue: 0.32, alpha: 1),
              sun: NSColor(srgbRed: 1, green: 0.83, blue: 0.55, alpha: 1), stripes: NSColor(srgbRed: 0.2, green: 0.04, blue: 0.24, alpha: 1))
    }

    private var tidePool: NSImage {
        cover(NSColor(srgbRed: 0.45, green: 0.85, blue: 0.95, alpha: 1), NSColor(srgbRed: 0.04, green: 0.18, blue: 0.42, alpha: 1),
              sun: NSColor(srgbRed: 0.93, green: 0.98, blue: 1, alpha: 1), stripes: NSColor(srgbRed: 0.03, green: 0.12, blue: 0.3, alpha: 1))
    }

    private var greenRoom: NSImage {
        cover(NSColor(srgbRed: 0.75, green: 0.93, blue: 0.45, alpha: 1), NSColor(srgbRed: 0.06, green: 0.3, blue: 0.2, alpha: 1),
              sun: NSColor(srgbRed: 1, green: 0.95, blue: 0.6, alpha: 1), stripes: NSColor(srgbRed: 0.04, green: 0.22, blue: 0.14, alpha: 1))
    }

    private func playSample(title: String = "Velvet Hours", artist: String = "The Lanterns", album: String = "Night Drive",
                            art: NSImage? = nil) {
        MusicManager.shared.showPreviewSong(
            title: title, artist: artist, album: album, art: art ?? velvetHours,
            duration: 214, elapsed: 77,
            lyrics: [(0, "We drove all night with the windows down"), (60, "So the city could hear us sing"),
                     (120, "And the radio sang it back")])
    }

    // MARK: - Rendering

    private func save(_ view: some View, _ name: String) throws {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, .dark))
        renderer.scale = 2
        renderer.isOpaque = false
        let image = try XCTUnwrap(renderer.nsImage, "couldn't render \(name)")
        let png = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(image.tiffRepresentation))?.representation(using: .png, properties: [:]))
        try png.write(to: output.appendingPathComponent("\(name).png"))
    }

    /// The closed notch's black shape with a glyph row, and optionally the attention row under it.
    /// A view model on the main screen (a fresh one has no screen and a zero-height notch).
    private func screenVM() -> NotchViewModel {
        let vm = NotchViewModel()
        vm.screenUUID = NSScreen.main?.displayUUID
        vm.hideOnClosed = false
        return vm
    }

    private func closed(_ row: some View, below: (some View)? = Optional<EmptyView>.none) -> some View {
        let vm = screenVM()
        return VStack(spacing: 0) {
            row
            if let below { below.padding(.horizontal, 8).padding(.bottom, 6) }
        }
        .padding(.horizontal, cornerRadiusInsets.closed.bottom)
        .background(Color.black)
        .clipShape(NotchShape(topCornerRadius: cornerRadiusInsets.closed.top, bottomCornerRadius: cornerRadiusInsets.closed.bottom))
        .environmentObject(vm)
        .fixedSize()
    }

    // MARK: - The pictures

    func testOpenPlayer() throws {
        playSample()
        try saveOpenPlayer("open-player")
        playSample(title: "Low Tide", artist: "Maren Vale", album: "Harbour Lights", art: tidePool)
        try saveOpenPlayer("open-player-blue")
        playSample(title: "Green Room", artist: "Juniper Ash", album: "Houseplants", art: greenRoom)
        try saveOpenPlayer("open-player-green")
    }

    private func saveOpenPlayer(_ name: String) throws {
        let vm = NotchViewModel()
        vm.open()
        @Namespace var namespace
        let view = VStack(alignment: .leading, spacing: 0) {
            NotchHeader().frame(height: 32)
            VinylBloomPlayer(albumArtNamespace: namespace)
        }
        .padding(.horizontal, cornerRadiusInsets.opened.top + 12)
        .padding(.bottom, 12)
        .frame(width: openNotchSize.width, height: openNotchSize.height, alignment: .top)
        .background { CoverWash() }
        .clipShape(NotchShape(topCornerRadius: cornerRadiusInsets.opened.top, bottomCornerRadius: cornerRadiusInsets.opened.bottom))
        .environmentObject(vm)
        try save(view, name)
    }

    func testClosedNotchMoments() throws {
        playSample()
        let vm = screenVM()
        try save(closed(LivingGlyphView(kind: .nowPlaying).environmentObject(vm)), "closed-music")
        try save(closed(LivingGlyphView(kind: .nowPlayingTitle).environmentObject(vm)), "closed-title")

        // The focus ring, as the timer glyph draws it (without starting the real timer)
        let height = max(vm.effectiveClosedNotchHeight - 12, 14)
        let timer = HStack(spacing: 8) {
            FocusRing(progress: 0.62, lineWidth: 2).padding(1).frame(width: height, height: height)
            Rectangle().fill(.black).frame(width: vm.closedNotchSize.width - cornerRadiusInsets.closed.top)
            Text("14:52").font(NitTheme.mono(11, medium: true)).foregroundStyle(.white).frame(width: 40, alignment: .trailing)
        }
        .frame(height: vm.effectiveClosedNotchHeight)
        try save(closed(timer), "closed-timer")

        PingCenter.shared.post(title: "Claude needs you", detail: "api · wants permission", status: .info, prominent: true,
                               activate: "com.mitchellh.ghostty", duration: 60, tag: "render-agent", badge: "You're up")
        try save(closed(LivingGlyphView(kind: .ping(.info)).environmentObject(vm),
                        below: PeekRow(kind: .ping(.info)).frame(width: 300)), "closed-agent")
        PingCenter.shared.post(title: "Design review", detail: "in 4 min · Zoom", status: .info, prominent: true,
                               link: URL(string: "https://zoom.us/j/1"), duration: 60, tag: "render-agent", badge: "Join")
        try save(closed(LivingGlyphView(kind: .ping(.info)).environmentObject(vm),
                        below: PeekRow(kind: .ping(.info)).frame(width: 300)), "closed-meeting")
        PingCenter.shared.dismiss(tag: "render-agent")
    }

    func testTrayCards() throws {
        let now = Date()
        let items: [ShelfItem] = [
            ShelfItem(kind: .text(string: "#FF4F7B"), source: .copied, addedAt: now.addingTimeInterval(-120)),
            ShelfItem(kind: .text(string: "{\"plan\":\"yearly\",\"price\":4.99,\"trial\":3}"), source: .copied, addedAt: now.addingTimeInterval(-300)),
            ShelfItem(kind: .text(string: "Can you send me the slides before lunch?"), source: .copied, addedAt: now.addingTimeInterval(-900)),
            ShelfItem(kind: .link(url: URL(string: "https://www.apple.com/macbook-pro")!), source: .copied,
                      addedAt: now.addingTimeInterval(-3600), pinned: true),
            ShelfItem(kind: .text(string: "1765800000"), source: .copied, addedAt: now.addingTimeInterval(-7200)),
        ]
        let row = HStack(alignment: .top, spacing: 10) {
            ForEach(items) { TrayCard(item: $0, thumbnail: nil, isSelected: false, isHovering: false, notice: nil) }
        }
        .padding(18)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        try save(row, "tray")
    }

    func testSelfieCard() throws {
        playSample(title: "Low Tide", artist: "Maren Vale", album: "Harbour Lights", art: tidePool)
        // A drawn stand-in for the photo: a silhouette by a window
        let w = 1200, h = 1200
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let sky = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                             colors: [NSColor(srgbRed: 0.98, green: 0.78, blue: 0.62, alpha: 1).cgColor,
                                      NSColor(srgbRed: 0.42, green: 0.55, blue: 0.78, alpha: 1).cgColor] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 0, y: h), options: [])
        ctx.setFillColor(NSColor(srgbRed: 0.13, green: 0.12, blue: 0.2, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: 430, y: 520, width: 340, height: 400))
        ctx.fillEllipse(in: CGRect(x: 220, y: -260, width: 760, height: 760))
        let photo = ctx.makeImage()!
        let music = MusicManager.shared
        let song = SelfieCard.Song(title: "Low Tide", artist: "Maren Vale", lyric: "So the city could hear us sing",
                                   cover: tidePool, grade: music.auraColors.map(Color.init(nsColor:)),
                                   palette: music.coverPalette)
        let png = try XCTUnwrap(SelfieCard.render(photo: photo, song: song))
        try png.write(to: output.appendingPathComponent("selfie-card.png"))
    }

    func testNotchStyles() throws {
        let r = cornerRadiusInsets
        func screen(_ title: String, _ detail: String, geometry: NotchGeometry, menu: CGFloat) -> some View {
            VStack(alignment: .leading, spacing: 10) {
                ZStack(alignment: .top) {
                    LinearGradient(colors: [Color(red: 0.35, green: 0.3, blue: 0.75), Color(red: 0.75, green: 0.35, blue: 0.6)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    Rectangle().fill(.white.opacity(0.88)).frame(height: menu)
                    Color.black
                        .frame(width: geometry.size.width + 2 * r.closed.bottom, height: geometry.size.height)
                        .clipShape(NotchShape(topCornerRadius: r.closed.top, bottomCornerRadius: r.closed.bottom,
                                              floating: geometry.kind == .pill))
                        .padding(.top, geometry.topInset)
                }
                .frame(width: 420, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                Text(title).font(.system(size: 17, weight: .semibold))
                Text(detail).font(.system(size: 13)).foregroundStyle(.secondary)
            }
            .frame(width: 420, alignment: .leading)
        }
        let notch = NotchGeometry.resolve(shape: .notch(CGRect(x: 0, y: 0, width: 185, height: 32)), style: .automatic,
                                          screenWidth: 1512, menuBar: 37)
        let matched = NotchGeometry.resolve(shape: .none, style: .automatic, screenWidth: 1470, menuBar: 24)
        let pill = NotchGeometry.resolve(shape: .cameraCutout(CGRect(x: 0, y: 0, width: 24, height: 32)), style: .automatic,
                                         screenWidth: 1512, menuBar: 37)
        let view = HStack(alignment: .top, spacing: 28) {
            screen("MacBook with a notch", "Grows out of the real notch.", geometry: notch, menu: 37)
            screen("Mac without a notch", "Gets a notch sized like a MacBook's.", geometry: matched, menu: 24)
            screen("MacBook Pro with Dynamic Island", "Floats as a pill around the camera.", geometry: pill, menu: 37)
        }
        .padding(8)
        .environment(\.colorScheme, .light)
        try save(view, "notch-styles")
    }
}
