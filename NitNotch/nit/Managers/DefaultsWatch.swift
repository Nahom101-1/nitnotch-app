//
//  DefaultsWatch.swift
//  NitNotch
//
//  Runs a block now and again whenever any of some settings change. Combining
//  `Defaults.publisher`s with `combineLatest` relied on each sending its current value on
//  subscription, which they didn't reliably do at launch: the clipboard history, the folder
//  watchers and GitHub Actions never started. This applies the settings directly first.
//

import Combine
import Defaults
import Foundation

extension Defaults {
    @MainActor
    static func watch(_ keys: _AnyKey..., perform body: @escaping @MainActor () -> Void) -> AnyCancellable {
        body()
        return publisher(keys: keys, options: [])
            .receive(on: DispatchQueue.main)
            .sink { _ in MainActor.assumeIsolated { body() } }
    }
}
