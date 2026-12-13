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
        let level = await XPCHelperClient.shared.currentScreenBrightness()
        let value = try XCTUnwrap(level, "the helper didn't answer")
        XCTAssert((0...1).contains(value))
    }

    func testAnswersTheAccessibilityQuestion() async {
        // Either answer is fine; it must come back rather than hang
        _ = await XPCHelperClient.shared.isAccessibilityAuthorized()
    }
}
