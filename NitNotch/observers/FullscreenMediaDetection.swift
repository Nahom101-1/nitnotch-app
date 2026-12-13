//
//  FullscreenMediaDetection.swift
//  NitNotch
//
//  Which displays have a full-screen app in front, for the notch to step aside. With "only
//  for the music app", only a full-screen player counts (a video, the music app itself):
//  a full-screen editor or terminal keeps the timer, lyrics and alerts.
//

import Combine
import Foundation
import Defaults
import MacroVisionKit

@MainActor
final class FullscreenMediaDetector: ObservableObject {
    static let shared = FullscreenMediaDetector()

    /// By display UUID: whether the notch should step aside there.
    @Published private(set) var fullscreenStatus: [String: Bool] = [:]

    private var spaces: [FullScreenMonitor.SpaceInfo] = []
    private var watching: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    private init() {
        watching = Task {
            for await spaces in await FullScreenMonitor.shared.spaceChanges() {
                self.spaces = spaces
                decide()
            }
        }
        // The player or the setting changing can change the answer without a Space changing
        MusicManager.shared.$bundleIdentifier.removeDuplicates().map { _ in }
            .merge(with: Defaults.publisher(.hideNotchOption, options: []).map { _ in })
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.decide() }
            .store(in: &cancellables)
    }

    private func decide() {
        let onlyMusic = Defaults[.hideNotchOption] == .nowPlayingOnly
        let player = MusicManager.shared.bundleIdentifier
        var status: [String: Bool] = [:]
        for space in spaces {
            guard let screen = space.screenUUID else { continue }
            status[screen] = onlyMusic ? player.map(space.runningApps.contains) ?? false : true
        }
        if status != fullscreenStatus { fullscreenStatus = status }
    }
}
