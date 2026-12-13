//
//  TrayRulesTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

@MainActor
final class TrayRulesTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_765_800_000)

    private func text(_ string: String, _ source: TraySource, ago: TimeInterval = 0, pinned: Bool = false) -> ShelfItem {
        ShelfItem(kind: .text(string: string), source: source, addedAt: now - ago, pinned: pinned)
    }

    func testCopyingTheSameThingMovesItToTheFront() {
        let old = text("hello", .copied, ago: 600, pinned: true)
        let other = text("other", .copied, ago: 300)
        let result = TrayRules.inserting(text("hello", .copied), into: [old, other])
        XCTAssertEqual(result.map(\.displayName), ["other", "hello"])
        XCTAssertTrue(result.last!.pinned, "re-copying keeps the pin")
    }

    func testOnlyUnpinnedScreenshotsAndCopiesExpire() {
        let items = [
            text("old copy", .copied, ago: 90_000),
            text("pinned copy", .copied, ago: 90_000, pinned: true),
            text("old file", .dropped, ago: 900_000),
            text("new copy", .copied, ago: 60),
        ]
        let gone = TrayRules.expired(items, now: now, after: 86_400)
        XCTAssertEqual(gone, [items[0].id])
        XCTAssertTrue(TrayRules.expired(items, now: now, after: nil).isEmpty)
    }

    func testCapsDropTheOldestUnpinned() {
        let items = (0..<5).map { text("c\($0)", .copied, ago: Double($0) * 10) } + [text("pin", .copied, ago: 999, pinned: true)]
        let over = TrayRules.overCap(items, cap: 3)
        // c3 and c4 are the oldest unpinned; the pinned one is untouchable
        XCTAssertEqual(over, [items[3].id, items[4].id])
    }

    func testCopiesStayInMemoryUnlessRememberedOrPinned() {
        let items = [text("a", .copied), text("b", .copied, pinned: true), text("c", .dropped)]
        XCTAssertEqual(TrayRules.persisted(items, rememberCopies: false).map(\.displayName), ["b", "c"])
        XCTAssertEqual(TrayRules.persisted(items, rememberCopies: true).count, 3)
    }

    func testNewestFirstAndFiltered() {
        let items = [text("old shot", .screenshot, ago: 100), text("copy", .copied, ago: 50), text("new shot", .screenshot)]
        XCTAssertEqual(TrayRules.ordered(items, filter: .screenshots).map(\.displayName), ["new shot", "old shot"])
        XCTAssertEqual(TrayRules.ordered(items, filter: .all).first?.displayName, "new shot")
    }

    func testShelfItemsSavedBeforeTheTrayStillLoad() throws {
        let json = #"[{"id":"7D2A6B8E-6A51-4C2B-9E0C-1F7B5D4E3A21","kind":{"type":"text","value":"saved"},"isTemporary":false}]"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let items = try decoder.decode([ShelfItem].self, from: Data(json.utf8))
        XCTAssertEqual(items.first?.source, .dropped)
        XCTAssertEqual(items.first?.pinned, false)
    }

    func testPinnedFirstThenNewestAndSearch() {
        let items = [text("deploy script", .copied, ago: 500, pinned: true), text("lunch at noon", .copied, ago: 10),
                     text("git push", .copied, ago: 100)]
        XCTAssertEqual(TrayRules.ordered(items, filter: .all).map(\.displayName), ["deploy script", "lunch at noon", "git push"])
        XCTAssertEqual(TrayRules.ordered(items, filter: .all, search: "GIT").map(\.displayName), ["git push"])
        XCTAssertTrue(TrayRules.ordered(items, filter: .all, search: "nothing").isEmpty)
    }

    func testCopyingADroppedItemKeepsItDropped() {
        let dropped = text("notes", .dropped, ago: 600)
        let result = TrayRules.inserting(text("notes", .copied), into: [dropped])
        XCTAssertEqual(result.map(\.source), [.dropped], "it stays until removed, not cleared as a copy")
    }
}
