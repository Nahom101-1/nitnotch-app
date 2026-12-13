//
//  SpotifyErrorTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class SpotifyErrorTests: XCTestCase {
    func testEachFailureSaysWhatToDo() {
        XCTAssertTrue(SpotifyStore.describe(SpotifyError.http(401)).contains("Reconnect"))
        XCTAssertTrue(SpotifyStore.describe(SpotifyError.http(403)).contains("Premium"))
        XCTAssertTrue(SpotifyStore.describe(SpotifyError.http(429)).contains("minute"))
        XCTAssertEqual(SpotifyStore.describe(URLError(.notConnectedToInternet)), "You're offline.")
    }
}
