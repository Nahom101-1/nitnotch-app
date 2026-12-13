//
//  SmartTextTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class SmartTextTests: XCTestCase {
    func testPlainSentencesStayPlain() {
        for text in ["hello", "Can you send me the file?", "TODO", "Meeting at 3", "1234", "Hello world, how are you"] {
            XCTAssertEqual(SmartText.detect(text), .plain, text)
        }
    }

    func testJSONFormatsAndMinifies() {
        let compact = #"{"b":1,"a":[1,2]}"#
        XCTAssertEqual(SmartText.detect(compact), .json)
        let titles = SmartText.actions(for: compact).map(\.title)
        XCTAssertTrue(titles.contains("Copy Formatted JSON"))
        XCTAssertEqual(SmartText.reformatJSON("{ \"a\" : 1 }", pretty: false), #"{"a":1}"#)
    }

    func testTimestamps() {
        guard case .timestamp(let date) = SmartText.detect("1765800000") else { return XCTFail("not a timestamp") }
        XCTAssertEqual(date.timeIntervalSince1970, 1_765_800_000)
        guard case .timestamp = SmartText.detect("1765800000123") else { return XCTFail("milliseconds") }
        XCTAssertEqual(SmartText.detect("0000000001"), .plain, "too early to be a real date")
    }

    func testColours() {
        guard case .color = SmartText.detect("#FF4F7B") else { return XCTFail("hex") }
        guard case .color = SmartText.detect("rgb(255, 79, 123)") else { return XCTFail("rgb") }
        let notations = SmartText.colorNotations(SmartText.parseColor("#ff4f7b")!)
        XCTAssertEqual(notations.first?.value, "#FF4F7B")
        XCTAssertEqual(notations[1].value, "rgb(255, 79, 123)")
        XCTAssertNil(SmartText.parseColor("#GGGGGG"))
    }

    func testBase64AndURLEncoding() {
        guard case .base64(let decoded) = SmartText.detect("SGVsbG8sIE5pdE5vdGNoIQ==") else { return XCTFail("base64") }
        XCTAssertEqual(decoded, "Hello, NitNotch!")
        guard case .urlEncoded(let url) = SmartText.detect("name%3DNit%20Notch%26x%3D1") else { return XCTFail("url") }
        XCTAssertEqual(url, "name=Nit Notch&x=1")
    }

    func testJWTPayload() {
        // {"alg":"HS256"}.{"sub":"nahom","n":1}.sig
        let token = "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJuYWhvbSIsIm4iOjF9.c2ln"
        XCTAssertEqual(SmartText.detect(token), .jwt)
        XCTAssertTrue(SmartText.decodeJWTPayload(token)?.contains("\"sub\" : \"nahom\"") ?? false)
    }

    func testCode() {
        XCTAssertEqual(SmartText.detect("func hello() {\n    print(\"hi\")\n}"), .code)
        XCTAssertEqual(SmartText.detect("git push origin main"), .code)
    }
}
