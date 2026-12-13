//
//  AttentionTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class AttentionTests: XCTestCase {
    func testOutcomesGetAttentionNotesDont() {
        XCTAssertTrue(Ping.isProminent(.ok, inCall: false))
        XCTAssertTrue(Ping.isProminent(.fail, inCall: false))
        XCTAssertFalse(Ping.isProminent(.info, inCall: false))
    }

    func testNothingGrowsDuringACall() {
        XCTAssertFalse(Ping.isProminent(.ok, inCall: true))
        XCTAssertFalse(Ping.isProminent(.fail, inCall: true))
    }

    func testSongChangesFlashAtMostEveryTenSeconds() {
        let start = Date()
        XCTAssertFalse(TrackChangeFlash.isTooSoon(after: nil, now: start))
        XCTAssertTrue(TrackChangeFlash.isTooSoon(after: start, now: start.addingTimeInterval(4)))
        XCTAssertFalse(TrackChangeFlash.isTooSoon(after: start, now: start.addingTimeInterval(10)))
    }
}
