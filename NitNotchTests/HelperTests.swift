//
//  HelperTests.swift
//  NitNotchTests
//
//  Round trips to the bundled helper. Read-only: nothing on the Mac is changed.
//

import XCTest
@testable import NitNotch

final class HelperTests: XCTestCase {
    func testReadsTheScreenBrightnessThroughTheHelper() async throws {
        // CI's virtual Macs have no built-in screen, so no brightness to read
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetActiveDisplayList(16, &displays, &count)
        guard displays.prefix(Int(count)).contains(where: { CGDisplayIsBuiltin($0) != 0 }) else {
            throw XCTSkip("no built-in display on this Mac")
        }
        let level = await XPCHelperClient.shared.currentScreenBrightness()
        let value = try XCTUnwrap(level, "the helper didn't answer")
        XCTAssert((0...1).contains(value))
    }

    func testAnswersTheAccessibilityQuestion() async {
        // Either answer is fine; it must come back rather than hang
        _ = await XPCHelperClient.shared.isAccessibilityAuthorized()
    }
}
