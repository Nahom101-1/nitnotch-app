//
//  ListeningLogTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class ListeningLogTests: XCTestCase {
    func testASongCountsAfterThirtySeconds() {
        XCTAssertFalse(ListeningLog.counts(played: 25, duration: 240))
        XCTAssertTrue(ListeningLog.counts(played: 30, duration: 240))
    }

    func testShortSongsCountAtHalfway() {
        XCTAssertTrue(ListeningLog.counts(played: 20, duration: 40))
        XCTAssertFalse(ListeningLog.counts(played: 15, duration: 40))
    }

    func testUnknownLengthUsesThirtySeconds() {
        XCTAssertFalse(ListeningLog.counts(played: 29, duration: 0))
        XCTAssertTrue(ListeningLog.counts(played: 30, duration: 0))
    }

    func testOnlyTheLastWeekIsKept() {
        let now = Date()
        let old = ListenedTrack(title: "Old", artist: "A", color: 0xFF0000, date: now.addingTimeInterval(-8 * 86_400))
        let recent = ListenedTrack(title: "New", artist: "B", color: 0x00FF00, date: now.addingTimeInterval(-3_600))
        XCTAssertEqual(ListeningLog.pruned([old, recent], now: now).map(\.title), ["New"])
    }
}
