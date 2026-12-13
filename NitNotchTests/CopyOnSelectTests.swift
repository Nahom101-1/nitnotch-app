//
//  CopyOnSelectTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class CopyOnSelectTests: XCTestCase {
    func testCopyRightAfterSelectingIsSkipped() {
        XCTAssertTrue(ClipboardWatcher.isSelectionCopy(sinceSelection: 0.2, sinceKeyDown: 30))
    }

    func testCommandCAfterSelectingIsKept() {
        // Selected 0.8 s ago, pressed ⌘C 0.1 s ago
        XCTAssertFalse(ClipboardWatcher.isSelectionCopy(sinceSelection: 0.8, sinceKeyDown: 0.1))
    }

    func testCopyLongAfterSelectingIsKept() {
        XCTAssertFalse(ClipboardWatcher.isSelectionCopy(sinceSelection: 4, sinceKeyDown: 60))
    }

    func testCopyWithoutSelectingIsKept() {
        XCTAssertFalse(ClipboardWatcher.isSelectionCopy(sinceSelection: nil, sinceKeyDown: 60))
    }

    @MainActor
    func testShareTitleIsTheFirstLineShortened() {
        XCTAssertEqual(TrayActions.shareTitle("Read 1 file\nran 1 shell command"), "Read 1 file")
        XCTAssertEqual(TrayActions.shareTitle("   \n"), "Text")
        XCTAssertEqual(TrayActions.shareTitle(String(repeating: "a", count: 80)).count, 60)
    }
}

final class LyricsWakeTests: XCTestCase {
    func testSleepsUntilTheNextLine() {
        let wait = ClosedLyricsModel.secondsUntilNextLine(times: [0, 10, 14], position: 13, rate: 1)
        XCTAssertEqual(wait, 1.03, accuracy: 0.001)
    }

    func testWaitIsCappedSoSeeksCatchUp() {
        XCTAssertEqual(ClosedLyricsModel.secondsUntilNextLine(times: [0, 60], position: 1, rate: 1), 2)
        XCTAssertEqual(ClosedLyricsModel.secondsUntilNextLine(times: [Double](), position: 1, rate: 1), 2)
    }

    func testFastPlaybackShortensTheWait() {
        let wait = ClosedLyricsModel.secondsUntilNextLine(times: [2], position: 1, rate: 2)
        XCTAssertEqual(wait, 0.53, accuracy: 0.001)
    }
}
