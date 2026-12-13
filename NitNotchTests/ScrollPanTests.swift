//
//  ScrollPanTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class ScrollPanTests: XCTestCase {
    func testBeginsPastTheThresholdThenChanges() {
        var pan = ScrollPan(direction: .down, threshold: 4)
        XCTAssertNil(pan.scroll(dx: 0, dy: 2, precise: true))
        XCTAssertEqual(pan.scroll(dx: 0, dy: 3, precise: true), .began(5))
        XCTAssertEqual(pan.scroll(dx: 0, dy: 1, precise: true), .changed(6))
        XCTAssertEqual(pan.end(), .ended(6))
        XCTAssertFalse(pan.isActive)
    }

    func testDiagonalAndTinyScrollsDontCount() {
        var pan = ScrollPan(direction: .down, threshold: 4)
        XCTAssertNil(pan.scroll(dx: 5, dy: 6, precise: true), "not mostly vertical")
        XCTAssertNil(pan.scroll(dx: 0, dy: 0.1, precise: true), "noise")
        XCTAssertEqual(pan.end(), .ended(0))
    }

    func testWheelStepsAreScaledAndReversingStartsOver() {
        var pan = ScrollPan(direction: .up, threshold: 4)
        XCTAssertEqual(pan.scroll(dx: 0, dy: -1, precise: false), .began(8))
        XCTAssertEqual(pan.scroll(dx: 0, dy: 1, precise: false), .changed(0), "the other way resets")
    }
}
