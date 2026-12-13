//
//  CallCheckTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class LightReadingTests: XCTestCase {
    func testEvenLightIsGood() {
        XCTAssertEqual(LightReading(center: 0.55, edges: 0.5).verdict, .good)
    }

    func testDarkFaceIsDark() {
        XCTAssertEqual(LightReading(center: 0.15, edges: 0.2).verdict, .dark)
    }

    func testBrightWindowBehindIsBacklit() {
        XCTAssertEqual(LightReading(center: 0.4, edges: 0.85).verdict, .backlit)
    }
}
