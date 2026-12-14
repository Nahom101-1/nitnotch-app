//
//  GlyphResolver.swift
//  NitNotch
//
//  Decides which living glyph owns the closed notch. One activity at a time,
//  highest priority first.
//

import Combine
import Defaults
import SwiftUI

enum GlyphKind: Hashable {
    case hud(SneakContentType)
    case musicFeedback(MusicFeedback.Kind)
    case airDrop
    case ping(Ping.Status)
    case buds
    case charging
    case focusTimer
    case trackChange
    case lyrics
    case nowPlaying
    case nowPlayingTitle
    case christmas

    var haloColor: Color {
        switch self {
        case .hud: return NitTheme.ember
        case .musicFeedback: return NitTheme.coral
        case .airDrop: return NitTheme.risoPink
        case .ping(let status): return status.color
        case .buds: return NitTheme.sky
        case .charging: return NitTheme.mint
        case .focusTimer: return NitTheme.orchid
        case .nowPlaying, .nowPlayingTitle, .trackChange, .lyrics: return NitTheme.coral
        case .christmas: return NitTheme.mint
        }
    }
}

enum GlyphResolver {
    /// The glyph to show in `vm`'s closed notch, or nil for the plain notch or idle face.
    @MainActor
    static func current(vm: NotchViewModel) -> GlyphKind? {
        guard vm.notchState == .closed else { return nil }
        // Over full-screen apps the notch stays quiet, except for what the user asked to hear
        // about and can act on: an agent that needs them, a build that failed
        if vm.hideOnClosed {
            if let ping = PingCenter.shared.current, ping.prominent, ping.isActionable { return .ping(ping.status) }
            return nil
        }
        // After the trial, the closed notch is a plain notch
        guard !LicenceStore.shared.isLocked else { return nil }
        let coordinator = NotchCoordinator.shared
        let music = MusicManager.shared

        let sneak = coordinator.sneakPeek
        if sneak.show, [.volume, .brightness, .backlight, .mic].contains(sneak.type) {
            return .hud(sneak.type)
        }
        if let feedback = MusicFeedback.shared.current { return .musicFeedback(feedback) }
        if ShareCenter.shared.isAirDropping { return .airDrop }
        if let ping = PingCenter.shared.current { return .ping(ping.status) }
        if BluetoothAudioManager.shared.recentConnection != nil { return .buds }
        if coordinator.expandingView.show, coordinator.expandingView.type == .battery,
           Defaults[.showPowerStatusNotifications] {
            return .charging
        }
        let closedStyle = Defaults[.closedNowPlaying]
        let showsMusic = coordinator.musicLiveActivityEnabled && closedStyle != .nothing
        // The title style already shows the new title; a flash on top would repeat it
        let flash = TrackChangeFlash.shared
        if flash.track != nil, flash.isReplay || (showsMusic && closedStyle != .title) { return .trackChange }
        let focus = FocusTimerManager.shared
        if focus.isActive || focus.justFinished { return .focusTimer }
        if (music.isPlaying || !music.isPlayerIdle), showsMusic {
            let placement = Defaults[.closedLyrics]
            if (placement == .left || placement == .right), music.showsClosedLyrics,
               ClosedLyricsModel.shared.wingWidth(screenUUID: vm.screenUUID) != nil {
                return .lyrics
            }
            return closedStyle == .title ? .nowPlayingTitle : .nowPlaying
        }
        // In the season, an idle notch shows the tree and the days to Christmas
        if FestiveSeason.showsNow() { return .christmas }
        return nil
    }
}

/// Republishes changes from every glyph source so views can observe one object.
@MainActor
final class GlyphSources: ObservableObject {
    static let shared = GlyphSources()

    private var cancellables = Set<AnyCancellable>()

    private init() {
        let publishers: [AnyPublisher<Void, Never>] = [
            NotchCoordinator.shared.objectWillChange.map { _ in }.eraseToAnyPublisher(),
            MusicManager.shared.objectWillChange.map { _ in }.eraseToAnyPublisher(),
            ShareCenter.shared.objectWillChange.map { _ in }.eraseToAnyPublisher(),
            BluetoothAudioManager.shared.objectWillChange.map { _ in }.eraseToAnyPublisher(),
            FocusTimerManager.shared.objectWillChange.map { _ in }.eraseToAnyPublisher(),
            PingCenter.shared.objectWillChange.map { _ in }.eraseToAnyPublisher(),
            TrackChangeFlash.shared.objectWillChange.map { _ in }.eraseToAnyPublisher(),
            MusicFeedback.shared.objectWillChange.map { _ in }.eraseToAnyPublisher(),
            ClosedLyricsModel.shared.objectWillChange.map { _ in }.eraseToAnyPublisher(),
            LicenceStore.shared.objectWillChange.map { _ in }.eraseToAnyPublisher(),
            Defaults.publisher(.christmasTheme).map { _ in }.eraseToAnyPublisher(),
        ]
        Publishers.MergeMany(publishers)
            .sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }
}
