//
//  MigrationTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class MigrationTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "nitnotch.tests.migrations.\(UUID().uuidString)"

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    func testOldKeyIsCopiedAndRemoved() {
        defaults.set(false, forKey: "boringShelf")
        Migrations.run(defaults, domain: suite, support: nil)
        XCTAssertEqual(defaults.object(forKey: "showShelf") as? Bool, false)
        XCTAssertNil(defaults.object(forKey: "boringShelf"))
    }

    func testNewValueWins() {
        defaults.set(false, forKey: "boringShelf")
        defaults.set(true, forKey: "showShelf")
        Migrations.run(defaults, domain: suite, support: nil)
        XCTAssertEqual(defaults.object(forKey: "showShelf") as? Bool, true)
    }

    func testMusicOffBecomesNothing() {
        defaults.set(false, forKey: "musicLiveActivityEnabled")
        Migrations.run(defaults, domain: suite, support: nil)
        XCTAssertEqual(defaults.string(forKey: "closedNowPlaying"), "nothing")
        XCTAssertEqual(defaults.object(forKey: "musicLiveActivityEnabled") as? Bool, true)
    }

    func testMirrorTurnsOnOnceForTheSelfie() {
        defaults.set(false, forKey: "showMirror")
        Migrations.run(defaults, domain: suite, support: nil)
        XCTAssertTrue(defaults.bool(forKey: "showMirror"))
        // Turned off again afterwards, it stays off
        defaults.set(false, forKey: "showMirror")
        Migrations.run(defaults, domain: suite, support: nil)
        XCTAssertFalse(defaults.bool(forKey: "showMirror"))
    }

    func testCustomNotchHeightBecomesTheRealNotch() {
        defaults.set("Custom height", forKey: "notchHeightMode")
        Migrations.run(defaults, domain: suite, support: nil)
        XCTAssertEqual(defaults.string(forKey: "notchHeightMode"), "Match real notch height")
    }

    func testTrayGlassOffBecomesASolidNotch() {
        defaults.set(false, forKey: "trayGlass")
        Migrations.run(defaults, domain: suite, support: nil)
        XCTAssertEqual(defaults.string(forKey: "notchMaterial"), "solid")
        XCTAssertNil(defaults.object(forKey: "trayGlass"))
    }

    func testShelfDirectoryIsCopied() throws {
        let support = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let old = support.appendingPathComponent("boringNotch/Shelf")
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        try Data("[]".utf8).write(to: old.appendingPathComponent("items.json"))
        Migrations.copyShelfDirectory(in: support)
        XCTAssertTrue(FileManager.default.fileExists(atPath: support.appendingPathComponent("NitNotch/Shelf/items.json").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: old.appendingPathComponent("items.json").path))
        try? FileManager.default.removeItem(at: support)
    }

    func testOldPlayLogIsDeleted() throws {
        let support = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: support) }
        let log = support.appendingPathComponent("NitNotch/listening.json")
        try FileManager.default.createDirectory(at: log.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("[]".utf8).write(to: log)
        Migrations.run(defaults, domain: suite, support: support)
        XCTAssertFalse(FileManager.default.fileExists(atPath: log.path))
    }
}
