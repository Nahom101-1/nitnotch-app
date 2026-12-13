//
//  ShareIconTests.swift
//  NitNotchTests
//
//  Share-service icons are kept small: their full TIFFs once held ~300 MB at launch.
//

import AppKit
import XCTest
@testable import NitNotch

@MainActor
final class ShareIconTests: XCTestCase {
    func testIconIsASmallPNG() throws {
        // An icon with a huge representation, like the system's share icons
        let big = NSImage(size: NSSize(width: 1024, height: 1024), flipped: false) { rect in
            NSColor.systemBlue.setFill()
            rect.fill()
            return true
        }
        let data = try XCTUnwrap(ShareCenter.iconPNG(big))
        let rep = try XCTUnwrap(NSBitmapImageRep(data: data))
        XCTAssertEqual(rep.pixelsWide, 64)
        XCTAssertEqual(rep.pixelsHigh, 64)
        XCTAssertLessThan(data.count, 20_000)
    }
}
