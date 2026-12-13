//
//  UnreadTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class UnreadTests: XCTestCase {
    func testBadgeCounts() {
        XCTAssertEqual(UnreadWatcher.count("3"), 3)
        XCTAssertEqual(UnreadWatcher.count("99+"), 99)
        XCTAssertEqual(UnreadWatcher.count("•"), 1)
    }

    func testOnlyIncreasesInWatchedAppsAreNews() {
        let previous = ["com.apple.MobileSMS": 1, "com.apple.mail": 5]
        let current = ["com.apple.MobileSMS": 3, "com.apple.mail": 4, "com.other.app": 9]
        let news = UnreadWatcher.newMessages(previous: previous, current: current,
                                             watched: ["com.apple.MobileSMS", "com.apple.mail"])
        XCTAssertEqual(news.map(\.0), ["com.apple.MobileSMS"])
        XCTAssertEqual(news.first?.1, 2)
    }
}
