//
//  BatteryAlertTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class BatteryAlertTests: XCTestCase {
    private typealias VM = BatteryStatusViewModel

    func testLowWarningsOncePerCrossing() {
        var armed = VM.AlertsArmed()
        XCTAssertEqual(VM.levelAlert(from: 21, to: 20, pluggedIn: false, armed: &armed), .low(20))
        XCTAssertNil(VM.levelAlert(from: 20, to: 19, pluggedIn: false, armed: &armed), "already warned at 20")
        XCTAssertEqual(VM.levelAlert(from: 11, to: 10, pluggedIn: false, armed: &armed), .low(10))
        XCTAssertNil(VM.levelAlert(from: 21, to: 20, pluggedIn: true, armed: &armed), "charging: no warning")
    }

    func testLowRearmsOnlyAfterRealCharging() {
        var armed = VM.AlertsArmed()
        _ = VM.levelAlert(from: 21, to: 20, pluggedIn: false, armed: &armed)
        _ = VM.levelAlert(from: 20, to: 21, pluggedIn: true, armed: &armed)
        XCTAssertNil(VM.levelAlert(from: 21, to: 20, pluggedIn: false, armed: &armed), "a brief replug doesn't re-arm")
        _ = VM.levelAlert(from: 24, to: 25, pluggedIn: true, armed: &armed)
        XCTAssertEqual(VM.levelAlert(from: 21, to: 20, pluggedIn: false, armed: &armed), .low(20))
    }

    func testFullDoesNotRepeatWhileHovering() {
        var armed = VM.AlertsArmed()
        XCTAssertEqual(VM.levelAlert(from: 99, to: 100, pluggedIn: true, armed: &armed), .full)
        XCTAssertNil(VM.levelAlert(from: 100, to: 99, pluggedIn: true, armed: &armed))
        XCTAssertNil(VM.levelAlert(from: 99, to: 100, pluggedIn: true, armed: &armed), "99↔100 flicker stays quiet")
        _ = VM.levelAlert(from: 100, to: 94, pluggedIn: true, armed: &armed)
        XCTAssertEqual(VM.levelAlert(from: 99, to: 100, pluggedIn: true, armed: &armed), .full)
    }

    func testFirstReadingIsNotACrossing() {
        var armed = VM.AlertsArmed()
        XCTAssertNil(VM.levelAlert(from: 0, to: 15, pluggedIn: false, armed: &armed))
    }
}
