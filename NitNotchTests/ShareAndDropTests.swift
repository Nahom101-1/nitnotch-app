//
//  ShareAndDropTests.swift
//  NitNotchTests
//

import AppKit
import UniformTypeIdentifiers
import XCTest
@testable import NitNotch

final class DropReaderTests: XCTestCase {
    func testURLFromEachForm() {
        XCTAssertEqual(DropReader.url(fromItem: URL(string: "https://apple.com")!), URL(string: "https://apple.com"))
        XCTAssertEqual(DropReader.url(fromItem: "file:///tmp/a.txt"), URL(fileURLWithPath: "/tmp/a.txt"))
        XCTAssertEqual(DropReader.url(fromItem: "/tmp/b.txt"), URL(fileURLWithPath: "/tmp/b.txt"))
        XCTAssertEqual(DropReader.url(fromItem: Data("https://example.com\n".utf8)), URL(string: "https://example.com"))
        XCTAssertNil(DropReader.url(fromItem: "not a url"))
        XCTAssertNil(DropReader.url(fromItem: 42))
    }

    func testReadsAFile() async {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("drop-\(UUID().uuidString).txt")
        try? "hi".write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        let dropped = await DropReader.read(NSItemProvider(contentsOf: url)!)
        XCTAssertEqual(dropped, .file(url))
    }

    func testReadsALink() async {
        let dropped = await DropReader.read(NSItemProvider(object: NSURL(string: "https://nitnotch.app")!))
        XCTAssertEqual(dropped, .link(URL(string: "https://nitnotch.app")!))
    }

    func testReadsText() async {
        let dropped = await DropReader.read(NSItemProvider(object: "Hello there" as NSString))
        XCTAssertEqual(dropped, .text("Hello there"))
    }
}

final class ShareTargetTests: XCTestCase {
    func testAirDropFirstShareMenuLast() {
        let mail = ShareTarget(id: "Mail", imageData: nil, supportsRawText: true)
        let airDrop = ShareTarget(id: "AirDrop", imageData: nil, supportsRawText: false)
        let ordered = ShareCenter.ordered([mail, .shareMenu, airDrop])
        XCTAssertEqual(ordered.map(\.id), ["AirDrop", "Mail", "System Share Menu"])
    }
}
