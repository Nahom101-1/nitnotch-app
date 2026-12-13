//
//  ClosedLyricsWingTests.swift
//  NitNotchTests
//
//  The lyrics wing is sized once per song, so the notch doesn't slide as lines change.
//

import XCTest
@testable import NitNotch

final class ClosedLyricsWingTests: XCTestCase {
    func testWingFitsTheWidestLineOfTheSong() {
        let lines = ["Can't feel it", "I can't feel my face when I'm with you", "oh"]
        let widest = ClosedLyricsModel.widestLine(lines)
        XCTAssertEqual(widest, ClosedLyricsModel.textWidth("I can't feel my face when I'm with you"))
        XCTAssertGreaterThan(widest, ClosedLyricsModel.textWidth("Can't feel it"))
    }

    func testWingIsTheSameForEveryLine() {
        // One width per song: nothing about the current line goes in
        let width = ClosedLyricsModel.wingWidth(songWidth: 150, available: 400)
        XCTAssertEqual(width, 158)
    }

    func testWingIsCappedAndNeedsRoom() {
        XCTAssertEqual(ClosedLyricsModel.wingWidth(songWidth: 900, available: 400), ClosedLyricsModel.maximumWing)
        XCTAssertEqual(ClosedLyricsModel.wingWidth(songWidth: 10, available: 400), ClosedLyricsModel.minimumWing)
        XCTAssertNil(ClosedLyricsModel.wingWidth(songWidth: 150, available: 60))
    }
}
