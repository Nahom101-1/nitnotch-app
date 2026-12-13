//
//  LyricsTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class LyricsParsingTests: XCTestCase {
    func testParsesMinutesSecondsAndHundredths() {
        let lines = MusicManager.parseLRC("[01:02.50] Hello")
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines[0].time, 62.5, accuracy: 0.001)
        XCTAssertEqual(lines[0].text, "Hello")
    }

    func testSingleDigitFractionIsTenths() {
        XCTAssertEqual(MusicManager.parseLRC("[00:12.5] x")[0].time, 12.5, accuracy: 0.001)
    }

    func testMillisecondTimestamps() {
        XCTAssertEqual(MusicManager.parseLRC("[00:12.345] x")[0].time, 12.345, accuracy: 0.0001)
    }

    func testTimestampWithoutFraction() {
        XCTAssertEqual(MusicManager.parseLRC("[3:07] x")[0].time, 187, accuracy: 0.001)
    }

    func testKeepsEmptyLinesAsInstrumentalGaps() {
        let lines = MusicManager.parseLRC("[00:01.00] Sing\n[00:05.00]\n[00:09.00] Again")
        XCTAssertEqual(lines.map(\.text), ["Sing", "", "Again"])
    }

    func testRepeatedTimestampsOnOneLine() {
        let lines = MusicManager.parseLRC("[00:20.00][00:01.00] Chorus")
        XCTAssertEqual(lines.map(\.time), [1, 20])
        XCTAssertEqual(lines.map(\.text), ["Chorus", "Chorus"])
    }

    func testIgnoresMetadataAndSortsByTime() {
        let lines = MusicManager.parseLRC("[ar: Someone]\n[00:10.00] B\n[00:02.00] A")
        XCTAssertEqual(lines.map(\.text), ["A", "B"])
    }
}

final class LyricsSearchURLTests: XCTestCase {
    private func query(_ url: URL?) -> [String: String] {
        let items = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems ?? []
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }

    func testAmpersandAndPlusSurviveEncoding() throws {
        let url = MusicManager.lyricsSearchURL(title: "Me + You", artist: "Simon & Garfunkel")
        let raw = try XCTUnwrap(url?.absoluteString)
        XCTAssertFalse(raw.contains("Simon%20&"), "a bare & would split the query")
        XCTAssertTrue(raw.contains("%2B"), "a bare + reads as a space")
        XCTAssertEqual(query(url)["artist_name"], "Simon & Garfunkel")
        XCTAssertEqual(query(url)["track_name"], "Me + You")
    }

    func testDiacriticsAreFolded() {
        XCTAssertEqual(query(MusicManager.lyricsSearchURL(title: "Café", artist: "Beyoncé"))["artist_name"], "Beyonce")
    }
}
