//
//  ClosedLyricsLine.swift
//  NitNotch
//
//  The current lyric line on the closed notch: in a wing beside the camera, or in
//  a band under it. Synced lyrics only; a guessed line in this little space reads wrong.
//

import Combine
import Defaults
import SwiftUI

/// The line on screen and how wide its wing may grow. Ticks only while closed lyrics
/// are on and something is playing.
@MainActor
final class ClosedLyricsModel: ObservableObject {
    static let shared = ClosedLyricsModel()

    /// A wing narrower than this reads as clutter; the band under the notch is used instead.
    nonisolated static let minimumWing: CGFloat = 80
    nonisolated static let maximumWing: CGFloat = 260
    nonisolated(unsafe) static let font = NSFont(name: "InstrumentSerif-Italic", size: 13) ?? .systemFont(ofSize: 13)

    @Published private(set) var line = ""
    /// Rendered width of the song's widest line. The wing takes this width for the whole
    /// song: sized per line, the notch slid sideways every time the words changed.
    @Published private(set) var songWidth: CGFloat = 0
    /// Free menu bar beside the notch, per display; refreshed every couple of seconds.
    @Published private(set) var freeSpace: [String: (left: CGFloat?, right: CGFloat)] = [:]

    private var task: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    private init() {}

    func start() {
        // Use the emitted values: a @Published sink runs before the property changes
        Defaults.publisher(.closedLyrics).map(\.newValue)
            .combineLatest(MusicManager.shared.$isPlaying.removeDuplicates())
            .sink { [weak self] placement, playing in self?.restart(placement: placement, playing: playing) }
            .store(in: &cancellables)
        // A seek, a new position report or new lyrics: wake now rather than at the planned time.
        // Received on the next run loop pass, once the properties hold the new values.
        MusicManager.shared.$elapsedTime.removeDuplicates().map { _ in }
            .merge(with: MusicManager.shared.$syncedLyrics.map { _ in })
            .receive(on: RunLoop.main)
            .sink { [weak self] in
                guard let self, self.task != nil else { return }
                self.restart(placement: Defaults[.closedLyrics], playing: MusicManager.shared.isPlaying)
            }
            .store(in: &cancellables)
        MusicManager.shared.$syncedLyrics
            .map { lines in Self.widestLine(lines.map(\.text)) }
            .removeDuplicates()
            .sink { [weak self] width in self?.songWidth = width }
            .store(in: &cancellables)
    }

    nonisolated static func textWidth(_ text: String) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    /// The width the wing needs for every line of a song (the "♪" of a gap included).
    nonisolated static func widestLine(_ lines: [String]) -> CGFloat {
        (lines.map { $0.trimmingCharacters(in: .whitespaces) } + ["♪"]).map(textWidth).max() ?? 0
    }

    /// The wing for a song this wide in this much free menu bar, or nil if it won't fit.
    nonisolated static func wingWidth(songWidth: CGFloat, available: CGFloat) -> CGFloat? {
        let wanted = min(max(songWidth + 8, minimumWing), maximumWing)
        let width = min(wanted, available - 8)
        return width >= minimumWing ? width : nil
    }

    private var appSwitches: NSObjectProtocol?

    private func restart(placement: ClosedLyricsPlacement, playing: Bool) {
        task?.cancel()
        task = nil
        guard placement != .off, playing else { return }
        task = Task { [weak self] in
            var nextSpaceCheck = Date.distantPast
            while !Task.isCancelled {
                guard let self else { return }
                if !NitRuntime.shared.isDisplayAsleep {
                    self.updateLine()
                    // App switches refresh it straight away (their menus differ); this is the fallback
                    if Date() >= nextSpaceCheck {
                        self.refreshFreeSpace()
                        nextSpaceCheck = Date().addingTimeInterval(10)
                    }
                }
                // Sleep until the next line is due instead of polling four times a second
                let music = MusicManager.shared
                let wait = Self.secondsUntilNextLine(times: music.syncedLyrics.lazy.map(\.time),
                                                     position: music.estimatedPlaybackPosition(),
                                                     rate: music.playbackRate)
                try? await Task.sleep(for: .seconds(wait))
            }
        }
        if appSwitches == nil {
            appSwitches = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.task != nil else { return }
                    self.refreshFreeSpace()
                }
            }
        }
    }

    /// Seconds until the next timed line, a little after it so it has begun; at most 2 s so
    /// seeks and lyrics without timings still catch up quickly.
    nonisolated static func secondsUntilNextLine(times: some Sequence<Double>, position: Double, rate: Double) -> Double {
        guard rate > 0, let next = times.first(where: { $0 > position }) else { return 2 }
        return min(max((next - position) / rate + 0.03, 0.05), 2)
    }

    private func updateLine() {
        let music = MusicManager.shared
        let text = music.lyricLine(at: music.estimatedPlaybackPosition())
            .trimmingCharacters(in: .whitespaces)
        // Instrumental gaps come through as empty lines
        let next = text.isEmpty ? "♪" : text
        guard next != line else { return }
        line = next
    }

    private func refreshFreeSpace() {
        var spaces: [String: (left: CGFloat?, right: CGFloat)] = [:]
        for screen in NSScreen.screens {
            guard let uuid = screen.displayUUID else { continue }
            spaces[uuid] = MenuBarSpace.free(on: screen, notchWidth: getClosedNotchSize(screenUUID: uuid).width)
        }
        // Only publish real changes: every publish redraws the closed notch
        let changed = spaces.count != freeSpace.count || spaces.contains { uuid, space in
            guard let old = freeSpace[uuid] else { return true }
            return abs(old.right - space.right) > 2 || abs((old.left ?? -1) - (space.left ?? -1)) > 2
        }
        if changed { freeSpace = spaces }
    }

    /// Width of the lyrics wing on `screenUUID`, or nil when the line doesn't fit beside
    /// the notch there (pinned menu bar apps, long app menus).
    func wingWidth(screenUUID: String?) -> CGFloat? {
        let placement = Defaults[.closedLyrics]
        guard placement == .left || placement == .right else { return nil }
        let space = screenUUID.flatMap { freeSpace[$0] }
        // Without Accessibility the app menus can't be measured; assume a modest gap
        let available = placement == .left ? (space?.left ?? 140) : (space?.right ?? 0)
        return Self.wingWidth(songWidth: songWidth, available: available)
    }
}

struct ClosedLyricsLine: View {
    var alignment: Alignment = .center
    var size: CGFloat = 13
    @ObservedObject var model = ClosedLyricsModel.shared
    @ObservedObject var music = MusicManager.shared

    /// Height of the band under the notch.
    static let bandHeight: CGFloat = 22

    var body: some View {
        ZStack(alignment: alignment) {
            Text(model.line)
                .font(NitTheme.titleSerif(size))
                .foregroundStyle(music.coverPalette.primaryText)
                .lineLimit(1)
                .truncationMode(.tail)
                .id(model.line)
                .transition(.asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .opacity),
                    removal: .move(edge: .top).combined(with: .opacity)
                ))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
        .clipped()
        .animation(NitTheme.openSpring, value: model.line)
    }
}

extension MusicManager {
    /// Closed-notch lyrics have something to show: playing, with synced lyrics loaded or
    /// on their way (a ♪ holds the place, so the notch doesn't collapse between songs).
    var showsClosedLyrics: Bool { isPlaying && (!syncedLyrics.isEmpty || isFetchingLyrics) }
}
