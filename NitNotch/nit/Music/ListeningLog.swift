//
//  ListeningLog.swift
//  NitNotch
//
//  Today's soundtrack: the songs you actually listened to today, each with its cover's
//  colour. Kept in a small file on this Mac for a week and never sent anywhere.
//

import AppKit
import Combine
import Defaults
import SwiftUI

struct ListenedTrack: Codable, Hashable, Identifiable {
    let title: String
    let artist: String
    /// The cover's accent colour as 0xRRGGBB.
    let color: UInt32
    let date: Date

    var id: String { "\(date.timeIntervalSince1970)\(title)" }
}

@MainActor
final class ListeningLog: ObservableObject {
    static let shared = ListeningLog()

    /// Every logged track, oldest first, at most `keepDays` old.
    @Published private(set) var tracks: [ListenedTrack] = []

    private static let keepDays = 7
    private let fileURL: URL?
    private var cancellables = Set<AnyCancellable>()
    private var ticker: Task<Void, Never>?
    /// The song being listened to and how long it has actually played.
    private var current: (key: String, played: TimeInterval, logged: Bool)?

    private init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        fileURL = support?.appendingPathComponent("NitNotch/listening.json")
        load()
    }

    var today: [ListenedTrack] {
        tracks.filter { Calendar.current.isDateInToday($0.date) }
    }

    /// A song counts once it has played for half its length, or 30 seconds, whichever is less.
    nonisolated static func counts(played: TimeInterval, duration: TimeInterval) -> Bool {
        let threshold = duration > 0 ? min(30, duration / 2) : 30
        return played >= threshold
    }

    func start() {
        MusicManager.shared.$isPlaying
            .removeDuplicates()
            .combineLatest(Defaults.publisher(.listeningLog).map(\.newValue))
            .sink { [weak self] playing, enabled in self?.setTicking(playing && enabled) }
            .store(in: &cancellables)
    }

    func clearToday() {
        tracks.removeAll { Calendar.current.isDateInToday($0.date) }
        current = current.map { ($0.key, $0.played, false) }
        save()
    }

    private func setTicking(_ on: Bool) {
        ticker?.cancel()
        guard on else { return }
        ticker = Task { [weak self] in
            let step: TimeInterval = 5
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(step))
                guard !Task.isCancelled else { return }
                self?.tick(step)
            }
        }
    }

    private func tick(_ seconds: TimeInterval) {
        let music = MusicManager.shared
        guard music.isPlaying, !music.songTitle.isEmpty else { return }
        let key = music.songTitle + "\u{1F}" + music.artistName
        if current?.key != key { current = (key, 0, false) }
        current?.played += seconds
        guard let entry = current, !entry.logged,
              Self.counts(played: entry.played, duration: music.songDuration) else { return }
        current?.logged = true
        // The cover's own accent, whatever colour mode the notch is in
        let palette = music.coverRender.map { CoverPalette(clusters: $0.clusters) } ?? .neutral
        let accent = NSColor(palette.accent).usingColorSpace(.sRGB) ?? .white
        let rgb = (UInt32(accent.redComponent * 255) << 16) | (UInt32(accent.greenComponent * 255) << 8)
            | UInt32(accent.blueComponent * 255)
        tracks.append(ListenedTrack(title: music.songTitle, artist: music.artistName, color: rgb, date: Date()))
        save()
    }

    private func load() {
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        tracks = Self.pruned((try? decoder.decode([ListenedTrack].self, from: data)) ?? [])
    }

    private func save() {
        guard let fileURL else { return }
        tracks = Self.pruned(tracks)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(tracks) else { return }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }

    nonisolated static func pruned(_ tracks: [ListenedTrack], now: Date = Date()) -> [ListenedTrack] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -keepDays, to: now) ?? now
        return tracks.filter { $0.date >= cutoff }
    }
}

/// A dot per song played today in its cover's colour; click for the list.
struct TodayStrip: View {
    @EnvironmentObject private var vm: NotchViewModel
    @ObservedObject private var log = ListeningLog.shared
    @ObservedObject private var music = MusicManager.shared
    @State private var showList = false

    private static let maxDots = 12

    var body: some View {
        let today = log.today
        // The popover and its flag live outside the `if`: clearing the list must still
        // close the popover and release the notch
        Group {
            if !today.isEmpty {
            Button { showList.toggle() } label: {
                HStack(spacing: 3) {
                    ForEach(today.suffix(Self.maxDots)) { track in
                        Circle()
                            .fill(Color(hex: track.color))
                            .frame(width: 5, height: 5)
                    }
                    if today.count > Self.maxDots {
                        Text("+\(today.count - Self.maxDots)")
                            .font(NitTheme.mono(8))
                            .foregroundStyle(music.ink.secondaryText)
                    }
                }
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Today's soundtrack")
            .accessibilityLabel("Today's soundtrack, \(today.count) songs")
            }
        }
        .popover(isPresented: $showList, arrowEdge: .bottom) {
            TodayList(tracks: today.reversed())
        }
        // Keeps the notch open while the list is up, as the battery popover does
        .onChange(of: showList) { vm.isBatteryPopoverActive = showList }
        .onChange(of: today.isEmpty) { if today.isEmpty { showList = false } }
        .onDisappear { if showList { vm.isBatteryPopoverActive = false } }
    }
}

private struct TodayList: View {
    let tracks: [ListenedTrack]

    var body: some View {
        VStack(alignment: .leading, spacing: NitTheme.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today's soundtrack").font(NitTheme.titleSerif(NitTheme.Size.heading))
                Spacer()
                Text("\(tracks.count) songs").nitLabel(.secondary)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: NitTheme.Space.s) {
                    ForEach(tracks) { track in
                        HStack(spacing: NitTheme.Space.s) {
                            Circle().fill(Color(hex: track.color)).frame(width: 8, height: 8)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(track.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                Text(track.artist).font(NitTheme.mono(NitTheme.Size.caption))
                                    .foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: NitTheme.Space.s)
                            Text(track.date, style: .time)
                                .font(NitTheme.mono(NitTheme.Size.caption))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .frame(maxHeight: 260)
            HStack {
                Text("Stays on this Mac.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Clear Today") { ListeningLog.shared.clearToday() }
                    .buttonStyle(.link)
                    .font(.caption)
            }
        }
        .padding(NitTheme.Space.l)
        .frame(width: 280)
    }
}
