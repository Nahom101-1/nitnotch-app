//
//  MediaKeyTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class MediaKeyTests: XCTestCase {
    private func data1(_ key: Int, down: Bool) -> Int { key << 16 | (down ? 0xA : 0xB) << 8 }

    func testDecodesKeyAndDirection() {
        XCTAssertEqual(MediaKey.decode(data1: data1(0, down: true))?.key, .volumeUp)
        XCTAssertEqual(MediaKey.decode(data1: data1(0, down: true))?.isDown, true)
        XCTAssertEqual(MediaKey.decode(data1: data1(7, down: false))?.isDown, false)
        XCTAssertNil(MediaKey.decode(data1: data1(16, down: true)), "play/pause isn't ours")
    }

    func testOptionShiftMakesQuarterSteps() {
        XCTAssertEqual(MediaKey.volumeUp.action(option: false, shift: false, command: false, optionAction: .showHUD), .volume(steps: 1))
        XCTAssertEqual(MediaKey.volumeDown.action(option: true, shift: true, command: false, optionAction: .showHUD), .volume(steps: -0.25))
    }

    func testOptionAloneDoesTheChosenThing() {
        XCTAssertEqual(MediaKey.volumeUp.action(option: true, shift: false, command: false, optionAction: .openSettings), .openSettings)
        XCTAssertEqual(MediaKey.brightnessUp.action(option: true, shift: false, command: false, optionAction: .showHUD), .showLevel)
    }

    func testCommandWithScreenKeysWorksTheKeyboardLight() {
        XCTAssertEqual(MediaKey.brightnessUp.action(option: false, shift: false, command: true, optionAction: .showHUD), .keyboard(steps: 1))
        XCTAssertEqual(MediaKey.brightnessDown.action(option: false, shift: false, command: false, optionAction: .showHUD), .screen(steps: -1))
    }
}
