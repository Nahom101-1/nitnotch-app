//
//  BatteryAlertTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class BatteryAlertTests: XCTestCase {
    func testLowWarningsOncePerCrossing() {
        XCTAssertEqual(BatteryStatusViewModel.levelAlert(from: 21, to: 20, pluggedIn: false), .low(20))
        XCTAssertNil(BatteryStatusViewModel.levelAlert(from: 20, to: 19, pluggedIn: false), "already warned at 20")
        XCTAssertEqual(BatteryStatusViewModel.levelAlert(from: 11, to: 10, pluggedIn: false), .low(10))
        XCTAssertNil(BatteryStatusViewModel.levelAlert(from: 21, to: 20, pluggedIn: true), "charging: no warning")
    }

    func testFullOnlyWhilePluggedIn() {
        XCTAssertEqual(BatteryStatusViewModel.levelAlert(from: 99, to: 100, pluggedIn: true), .full)
        XCTAssertNil(BatteryStatusViewModel.levelAlert(from: 100, to: 100, pluggedIn: true))
    }

    func testFirstReadingIsNotACrossing() {
        XCTAssertNil(BatteryStatusViewModel.levelAlert(from: 0, to: 15, pluggedIn: false))
    }
}
