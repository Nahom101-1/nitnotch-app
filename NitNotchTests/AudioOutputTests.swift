//
//  AudioOutputTests.swift
//  NitNotchTests
//

import CoreAudio
import XCTest
@testable import NitNotch

final class AudioOutputTests: XCTestCase {
    func testListsTheCurrentOutput() throws {
        let outputs = AudioOutputs.all()
        // CI machines can have no audio hardware at all
        try XCTSkipIf(outputs.isEmpty, "No sound outputs on this machine")
        let current = try XCTUnwrap(AudioOutputs.current)
        XCTAssertTrue(outputs.contains { $0.id == current }, "the device in use is offered")
        XCTAssertTrue(outputs.allSatisfy { !$0.name.isEmpty })
    }

    func testSymbols() {
        XCTAssertEqual(AudioOutput(id: 1, name: "Nahom's AirPods Pro", transport: kAudioDeviceTransportTypeBluetooth).symbol, "airpods")
        XCTAssertEqual(AudioOutput(id: 1, name: "WH-1000XM5", transport: kAudioDeviceTransportTypeBluetooth).symbol, "headphones")
        XCTAssertEqual(AudioOutput(id: 1, name: "Living Room", transport: kAudioDeviceTransportTypeAirPlay).symbol, "airplay.audio")
        XCTAssertEqual(AudioOutput(id: 1, name: "MacBook Pro Speakers", transport: kAudioDeviceTransportTypeBuiltIn).symbol, "laptopcomputer")
    }
}
