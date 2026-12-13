//
//  FocusTimerTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class FocusTimerTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_765_800_000)

    func testATimerSurvivesARelaunch() {
        let running = FocusTimerManager.Saved(endDate: now.addingTimeInterval(600), pausedRemaining: nil, duration: 1500)
        XCTAssertEqual(FocusTimerManager.resume(running, now: now), .running(now.addingTimeInterval(600)))
        let paused = FocusTimerManager.Saved(endDate: nil, pausedRemaining: 300, duration: 1500)
        XCTAssertEqual(FocusTimerManager.resume(paused, now: now), .paused(300))
    }

    func testATimerThatEndedWhileClosed() {
        let recent = FocusTimerManager.Saved(endDate: now.addingTimeInterval(-120), pausedRemaining: nil, duration: 1500)
        XCTAssertEqual(FocusTimerManager.resume(recent, now: now), .endedRecently)
        let old = FocusTimerManager.Saved(endDate: now.addingTimeInterval(-3600), pausedRemaining: nil, duration: 1500)
        XCTAssertEqual(FocusTimerManager.resume(old, now: now), .stale)
    }

    func testClock() {
        XCTAssertEqual(FocusTimerButton.clock(1499.2), "25:00")
        XCTAssertEqual(FocusTimerButton.clock(3900), "1:05:00")
    }

    func testShortHeaderTime() {
        XCTAssertEqual(FocusTimerButton.short(720), "12m")
        XCTAssertEqual(FocusTimerButton.short(61), "2m")
        XCTAssertEqual(FocusTimerButton.short(45), "45s")
    }
}
