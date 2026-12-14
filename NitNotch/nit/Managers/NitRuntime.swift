//
//  NitRuntime.swift
//  NitNotch
//
//  App-wide conditions that decide whether animations should run at all.
//

import Combine
import Foundation
import Darwin

@MainActor
final class NitRuntime: ObservableObject {
    static let shared = NitRuntime()

    /// Displays are asleep: nothing on screen, so every timeline pauses.
    @Published var isDisplayAsleep = false

    private init() {}

    private var trim: Task<Void, Never>?

    /// Hands freed memory back to the system a few seconds after the open notch or the
    /// settings window goes away. Malloc otherwise keeps those pages, which after the first
    /// open is roughly half of NitNotch's footprint.
    func trimMemorySoon() {
        trim?.cancel()
        trim = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            await Task.detached(priority: .background) { _ = malloc_zone_pressure_relief(nil, 0) }.value
        }
    }
}
