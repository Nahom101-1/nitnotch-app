//
//  VolumeManagerTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

@MainActor
final class VolumeManagerTests: XCTestCase {
    /// Reads only; never changes the Mac's volume.
    func testReadsTheSameVolumeAsTheSystem() throws {
        var error: NSDictionary?
        let reply = NSAppleScript(source: "output volume of (get volume settings)")?.executeAndReturnError(&error)
        let system = try XCTUnwrap(reply?.int32Value, "no output device to compare with")
        XCTAssertEqual(Double(VolumeManager.shared.rawVolume) * 100, Double(system), accuracy: 1.5)
    }
}
