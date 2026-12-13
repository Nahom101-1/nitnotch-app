//
//  NitRuntime.swift
//  NitNotch
//
//  App-wide conditions that decide whether animations should run at all.
//

import Combine
import Foundation

@MainActor
final class NitRuntime: ObservableObject {
    static let shared = NitRuntime()

    /// Displays are asleep: nothing on screen, so every timeline pauses.
    @Published var isDisplayAsleep = false

    private init() {}
}
