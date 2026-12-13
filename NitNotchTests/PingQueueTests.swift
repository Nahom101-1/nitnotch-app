//
//  PingQueueTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

@MainActor
final class PingQueueTests: XCTestCase {
    override func tearDown() async throws {
        for tag in ["test-long", "test-short", "test-app"] { PingCenter.shared.dismiss(tag: tag) }
        try await Task.sleep(for: .milliseconds(300))
    }

    func testALongPingMakesRoomAndComesBack() async throws {
        let pings = PingCenter.shared
        pings.post(title: "Meeting soon", detail: nil, status: .info, prominent: true, duration: 120, tag: "test-long")
        XCTAssertEqual(pings.current?.tag, "test-long")
        pings.post(title: "Build failed", detail: nil, status: .fail, duration: 3, tag: "test-short")
        XCTAssertEqual(pings.current?.tag, "test-long", "the long one stays a moment")
        try await Task.sleep(for: .seconds(4.6))
        XCTAssertEqual(pings.current?.tag, "test-short", "then the new one gets the notch")
        try await Task.sleep(for: .seconds(3.6))
        XCTAssertEqual(pings.current?.tag, "test-long", "and the long one comes back")
    }

    func testGoingToTheAppClearsItsPing() async throws {
        let pings = PingCenter.shared
        pings.post(title: "Claude needs you", detail: nil, status: .info, prominent: true,
                   activate: "com.example.terminal", duration: 120, tag: "test-app")
        XCTAssertEqual(pings.current?.tag, "test-app")
        pings.dismiss(activating: "com.example.terminal")
        XCTAssertNil(pings.current)
    }
}
