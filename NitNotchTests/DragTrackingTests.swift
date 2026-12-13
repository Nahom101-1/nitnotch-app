//
//  DragTrackingTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class DragTrackingTests: XCTestCase {
    private let region = CGRect(x: 100, y: 900, width: 200, height: 100)

    func testAFileDraggedIntoTheRegionEntersAndExits() {
        var t = DragTracking()
        t.press()
        XCTAssertNil(t.drag(at: CGPoint(x: 0, y: 0), in: region) { true })
        XCTAssertEqual(t.drag(at: CGPoint(x: 150, y: 950), in: region) { true }, .entered)
        XCTAssertNil(t.drag(at: CGPoint(x: 160, y: 950), in: region) { true })
        XCTAssertEqual(t.drag(at: CGPoint(x: 0, y: 0), in: region) { true }, .exited)
    }

    func testOrdinaryDragsStopAskingThePasteboard() {
        var t = DragTracking()
        t.press()
        var asked = 0
        for _ in 0..<50 { _ = t.drag(at: CGPoint(x: 150, y: 950), in: region) { asked += 1; return false } }
        XCTAssertEqual(asked, DragTracking.patience)
    }

    func testNothingWithoutAPress() {
        var t = DragTracking()
        XCTAssertNil(t.drag(at: CGPoint(x: 150, y: 950), in: region) { true })
        t.press()
        t.release()
        XCTAssertNil(t.drag(at: CGPoint(x: 150, y: 950), in: region) { true })
    }
}
