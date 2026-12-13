//
//  TrayQuickActionTests.swift
//  NitNotchTests
//

import AppKit
import XCTest
@testable import NitNotch

final class TrayQuickActionTests: XCTestCase {
    private func image(text: String) -> CGImage {
        let size = NSSize(width: 600, height: 160)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 600, pixelsHigh: 160, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        (text as NSString).draw(at: NSPoint(x: 20, y: 50),
                                withAttributes: [.font: NSFont.systemFont(ofSize: 48, weight: .bold), .foregroundColor: NSColor.black])
        NSGraphicsContext.restoreGraphicsState()
        return rep.cgImage!
    }

    func testReadsTextInAnImage() async {
        let text = await TrayQuickAction.recognizeText(in: image(text: "Hello NitNotch"))
        XCTAssertTrue(text.contains("Hello"), "got \(text)")
    }

    func testHalfSizeAndJPEG() throws {
        let source = image(text: "x")
        let half = try XCTUnwrap(TrayQuickAction.encode(source, scale: 0.5, as: .png))
        XCTAssertEqual(NSBitmapImageRep(data: half)?.pixelsWide, 300)
        let jpeg = try XCTUnwrap(TrayQuickAction.encode(source, scale: 1, as: .jpeg))
        XCTAssertEqual(jpeg.prefix(2), Data([0xFF, 0xD8]), "JPEG magic")
    }
}
