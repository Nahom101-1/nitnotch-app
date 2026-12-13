//
//  NextUpTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class NextUpTests: XCTestCase {
    func testReadsTheNextSongFromSpotifysQueue() {
        let json = #"{"currently_playing":{"name":"Now"},"queue":[{"name":"Like a Tattoo","artists":[{"name":"Sade"}]},{"name":"Later"}]}"#
        XCTAssertEqual(SpotifyStore.decodeNextUp(Data(json.utf8)), .init(title: "Like a Tattoo", artist: "Sade"))
    }

    func testAnEmptyQueueHasNothingNext() {
        XCTAssertNil(SpotifyStore.decodeNextUp(Data(#"{"currently_playing":null,"queue":[]}"#.utf8)))
    }
}
