//
//  DefaultsWatchTests.swift
//  NitNotchTests
//

import Combine
import Defaults
import XCTest
@testable import NitNotch

@MainActor
final class DefaultsWatchTests: XCTestCase {
    private let key = Defaults.Key<Bool>("defaultsWatchTest", default: false)

    override func tearDown() {
        Defaults.reset(key)
    }

    func testRunsNowAndOnEveryChange() async throws {
        var seen: [Bool] = []
        let watching = Defaults.watch(key) { seen.append(Defaults[self.key]) }
        XCTAssertEqual(seen, [false], "applies the current value straight away")

        Defaults[key] = true
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(seen, [false, true])
        watching.cancel()
    }
}
