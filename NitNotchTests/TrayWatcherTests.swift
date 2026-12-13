//
//  TrayWatcherTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class TrayWatcherTests: XCTestCase {
    func testPasswordManagerCopiesAreNeverKept() {
        XCTAssertFalse(ClipboardWatcher.shouldKeep(types: ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"],
                                                   frontmost: nil, excluded: []))
        XCTAssertFalse(ClipboardWatcher.shouldKeep(types: ["public.utf8-plain-text", "org.nspasteboard.TransientType"],
                                                   frontmost: nil, excluded: []))
    }

    func testCopiesFromExcludedAppsAreNeverKept() {
        XCTAssertFalse(ClipboardWatcher.shouldKeep(types: ["public.utf8-plain-text"], frontmost: "com.bitwarden.desktop",
                                                   excluded: ["com.bitwarden.desktop"]))
        XCTAssertTrue(ClipboardWatcher.shouldKeep(types: ["public.utf8-plain-text"], frontmost: "com.apple.Notes",
                                                  excluded: ["com.bitwarden.desktop"]))
    }

    func testOnlyScreenCapturesCount() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertFalse(FolderWatcher.isScreenCapture(file))

        // What macOS's screenshot tool sets: a binary plist `true`
        let value = try PropertyListSerialization.data(fromPropertyList: true, format: .binary, options: 0)
        let result = value.withUnsafeBytes {
            setxattr(file.path, "com.apple.metadata:kMDItemIsScreenCapture", $0.baseAddress, value.count, 0, 0)
        }
        XCTAssertEqual(result, 0)
        XCTAssertTrue(FolderWatcher.isScreenCapture(file))
    }

    func testOnlyFinishedInternetDownloadsCount() throws {
        let dir = FileManager.default.temporaryDirectory
        let done = dir.appendingPathComponent(UUID().uuidString + ".pdf")
        let partial = dir.appendingPathComponent(UUID().uuidString + ".pdf.crdownload")
        let local = dir.appendingPathComponent(UUID().uuidString + ".pdf")
        for file in [done, partial, local] { try Data("x".utf8).write(to: file) }
        defer { [done, partial, local].forEach { try? FileManager.default.removeItem(at: $0) } }
        let mark = Data("0083;6745a1b2;Safari;".utf8)
        for file in [done, partial] {
            _ = mark.withUnsafeBytes { setxattr(file.path, "com.apple.quarantine", $0.baseAddress, mark.count, 0, 0) }
        }
        XCTAssertTrue(FolderWatcher.isFinishedDownload(done))
        XCTAssertFalse(FolderWatcher.isFinishedDownload(partial), "still downloading")
        XCTAssertFalse(FolderWatcher.isFinishedDownload(local), "copied in, not downloaded")
    }
}
