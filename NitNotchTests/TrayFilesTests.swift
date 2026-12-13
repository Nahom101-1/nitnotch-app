//
//  TrayFilesTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class TrayFilesTests: XCTestCase {
    private var folder: URL!
    private var storage: TemporaryFileStorageService!

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("tray-files-\(UUID().uuidString)")
        storage = TemporaryFileStorageService(folder: folder)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    func testFilesGetTheirNameAndCanBeRemoved() async throws {
        let made = await storage.createTempFile(for: .data(Data([1, 2]), suggestedName: "../../etc/Photo.png"))
        let file = try XCTUnwrap(made)
        XCTAssertEqual(file.lastPathComponent, "Photo.png", "only the name, never a path")
        XCTAssertTrue(file.path.hasPrefix(folder.path))
        storage.removeTemporaryFileIfNeeded(at: file)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.deletingLastPathComponent().path))
    }

    func testNeverDeletesOutsideItsFolder() throws {
        let outside = FileManager.default.temporaryDirectory.deletingLastPathComponent().appendingPathComponent("keep-\(UUID().uuidString).txt")
        try "x".write(to: outside, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: outside) }
        storage.removeTemporaryFileIfNeeded(at: outside)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outside.path))
    }

    func testSweepKeepsOnlyWhatItemsStillUse() async throws {
        let keptFile = await storage.createTempFile(for: .text("keep"))
        let droppedFile = await storage.createTempFile(for: .text("drop"))
        let kept = try XCTUnwrap(keptFile)
        let dropped = try XCTUnwrap(droppedFile)
        storage.sweep(keeping: [kept.standardizedFileURL.path])
        XCTAssertTrue(FileManager.default.fileExists(atPath: kept.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dropped.path))
    }

    @MainActor
    func testSavedItemsStillDecode() throws {
        // As written by versions before the Tray: no source, date or pin
        let json = #"[{"id":"6F1D3C1A-1B2C-4D5E-8F90-123456789ABC","kind":{"type":"text","value":"hello"},"isTemporary":false}]"#
        let items = try JSONDecoder().decode([ShelfItem].self, from: Data(json.utf8))
        XCTAssertEqual(items.first?.kind, .text(string: "hello"))
        XCTAssertEqual(items.first?.source, .dropped)
        let again = try JSONDecoder().decode([ShelfItem].self, from: JSONEncoder().encode(items))
        XCTAssertEqual(again.first?.kind, .text(string: "hello"))
    }
}

@MainActor
final class TraySavingTests: XCTestCase {
    func testSavesAndLoadsAndSurvivesADamagedItem() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("tray-\(UUID().uuidString)/items.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let store = ShelfPersistenceService(file: file)
        store.save([ShelfItem(kind: .text(string: "one")), ShelfItem(kind: .link(url: URL(string: "https://a.b")!))])
        store.flush()
        XCTAssertEqual(store.load().map(\.kind), [.text(string: "one"), .link(url: URL(string: "https://a.b")!)])

        // One item damaged by hand: the other still loads
        var json = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [[String: Any]]
        json[0]["kind"] = ["type": "nonsense"]
        try JSONSerialization.data(withJSONObject: json).write(to: file)
        XCTAssertEqual(store.load().map(\.kind), [.link(url: URL(string: "https://a.b")!)])
    }
}


@MainActor
final class TrayExpiryTests: XCTestCase {
    func testNextExpiryIsTheOldestUnpinnedHeldItem() {
        let now = Date()
        let items = [
            ShelfItem(kind: .text(string: "pinned"), source: .copied, addedAt: now.addingTimeInterval(-500), pinned: true),
            ShelfItem(kind: .text(string: "dropped"), source: .dropped, addedAt: now.addingTimeInterval(-900)),
            ShelfItem(kind: .text(string: "old copy"), source: .copied, addedAt: now.addingTimeInterval(-300)),
            ShelfItem(kind: .text(string: "new copy"), source: .copied, addedAt: now.addingTimeInterval(-100)),
        ]
        XCTAssertEqual(TrayRules.nextExpiry(items, after: 3600), now.addingTimeInterval(3300))
        XCTAssertNil(TrayRules.nextExpiry(items, after: nil), "never clearing means no timer")
        XCTAssertNil(TrayRules.nextExpiry([items[0], items[1]], after: 3600), "nothing that expires")
    }
}
