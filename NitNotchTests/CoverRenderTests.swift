//
//  CoverRenderTests.swift
//  NitNotchTests
//

import AppKit
import XCTest
@testable import NitNotch

final class CoverRenderTests: XCTestCase {
    /// Exactly `width` × `height` pixels (lockFocus would draw at the screen's 2×).
    private func image(width: Int, height: Int, color: NSColor) -> NSImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(color.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return NSImage(cgImage: context.makeImage()!, size: NSSize(width: width, height: height))
    }

    func testWideArtIsCroppedSquareNotSquashed() throws {
        let render = try XCTUnwrap(CoverRender.make(from: image(width: 1600, height: 900, color: .systemRed)))
        let cg = try XCTUnwrap(render.thumbnail.cgImage(forProposedRect: nil, context: nil, hints: nil))
        XCTAssertEqual(cg.width, cg.height)
        XCTAssertLessThanOrEqual(cg.width, 256)
    }

    func testSmallArtIsNotUpscaled() throws {
        let render = try XCTUnwrap(CoverRender.make(from: image(width: 100, height: 100, color: .systemBlue)))
        let cg = try XCTUnwrap(render.thumbnail.cgImage(forProposedRect: nil, context: nil, hints: nil))
        XCTAssertLessThanOrEqual(cg.width, 100)
    }

    func testDominantColourIsFound() throws {
        let render = try XCTUnwrap(CoverRender.make(from: image(width: 300, height: 300, color: .systemGreen)))
        let top = try XCTUnwrap(render.clusters.first)
        XCTAssertGreaterThan(top.weight, 0.9)
    }

    func testTextureIsProduced() throws {
        XCTAssertNotNil(try XCTUnwrap(CoverRender.make(from: image(width: 512, height: 512, color: .systemPink))).texture)
    }
}

final class TimeFormatTests: XCTestCase {
    func testMinutesAndHours() {
        XCTAssertEqual(WaveformScrubber.timeString(0), "0:00")
        XCTAssertEqual(WaveformScrubber.timeString(65.9), "1:05")
        XCTAssertEqual(WaveformScrubber.timeString(3725), "1:02:05")
    }
}
