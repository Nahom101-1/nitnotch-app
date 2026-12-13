//
//  FeedbackTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class FeedbackTests: XCTestCase {
    func testEmptyMessageSendsNothing() {
        XCTAssertNil(FeedbackPayload.make(kind: .bug, message: "  \n ", email: "", includeSystem: true))
    }

    func testOnlyWhatTheUserAllowsIsIncluded() throws {
        let payload = try XCTUnwrap(FeedbackPayload.make(kind: .idea, message: " Lyrics please ",
                                                         email: " ", includeSystem: false))
        XCTAssertEqual(payload.message, "Lyrics please")
        XCTAssertNil(payload.email)
        XCTAssertNil(payload.appVersion)
        XCTAssertNil(payload.macOS)
        XCTAssertEqual(payload.website, "")
    }

    func testLongMessagesAreCapped() throws {
        let payload = try XCTUnwrap(FeedbackPayload.make(kind: .other, message: String(repeating: "a", count: 9000),
                                                         email: "", includeSystem: true))
        XCTAssertEqual(payload.message.count, FeedbackPayload.maxMessage)
    }

    func testIssueFallbackCarriesTheText() throws {
        let payload = FeedbackPayload(kind: .bug, message: "Shelf & clips", email: nil, appVersion: "1.0.0", macOS: nil)
        let url = FeedbackSender.issueURL(for: payload).absoluteString
        XCTAssertTrue(url.contains("Shelf%20%26%20clips") || url.contains("Shelf+%26+clips"), url)
        XCTAssertTrue(url.contains("NitNotch%201.0.0"), url)
    }
}
