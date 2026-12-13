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

final class BatteryReadingTests: XCTestCase {
    func testReadsAPercentagePowerSource() throws {
        let r = try XCTUnwrap(BatteryStatusViewModel.reading(from: [
            "Current Capacity": 64, "Max Capacity": 100, "Power Source State": "AC Power",
            "Is Charging": true, "Time to Full Charge": 42,
        ]))
        XCTAssertEqual(r.level, 64)
        XCTAssertTrue(r.pluggedIn)
        XCTAssertTrue(r.charging)
        XCTAssertEqual(r.minutesToFull, 42)
    }

    func testRawCapacityBecomesAPercentage() throws {
        let r = try XCTUnwrap(BatteryStatusViewModel.reading(from: [
            "Current Capacity": 2500, "Max Capacity": 5000, "Power Source State": "Battery Power",
            "Time to Full Charge": -1,
        ]))
        XCTAssertEqual(r.level, 50)
        XCTAssertFalse(r.pluggedIn)
        XCTAssertEqual(r.minutesToFull, 0, "-1 means macOS is still estimating")
    }

    /// On a MacBook, the live reading matches pmset.
    func testLiveReadingMatchesPmset() throws {
        let pmset = Process()
        pmset.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        pmset.arguments = ["-g", "batt"]
        let pipe = Pipe()
        pmset.standardOutput = pipe
        try pmset.run()
        pmset.waitUntilExit()
        let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        guard let match = text.range(of: #"(\d+)%"#, options: .regularExpression) else {
            throw XCTSkip("no battery on this Mac")
        }
        let percent = try XCTUnwrap(Float(text[match].dropLast()))
        let reading = try XCTUnwrap(BatteryStatusViewModel.read())
        XCTAssertEqual(reading.level, percent, accuracy: 1)
        XCTAssertEqual(reading.pluggedIn, text.contains("AC Power"))
    }
}

