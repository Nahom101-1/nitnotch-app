//
//  TimerRingTests.swift
//  NitNotchTests
//

import AppKit
import XCTest
@testable import NitNotch

final class TimerRingTests: XCTestCase {
    private func cluster(_ color: NSColor, _ weight: Double) -> ColorCluster { ColorCluster(color: color, weight: weight) }

    func testABlueCoverGetsAWarmRing() {
        let ring = CoverPalette.contrast(for: [cluster(NSColor(srgbRed: 0.1, green: 0.3, blue: 0.9, alpha: 1), 0.8)])
        let hue = ring.hsb.h
        XCTAssertTrue(hue < 0.17 || hue > 0.95, "expected orange-ish, got hue \(hue)")
        XCTAssertGreaterThan(ring.hsb.b, 0.9)
    }

    func testAGreyCoverUsesCoral() {
        let ring = CoverPalette.contrast(for: [cluster(.init(white: 0.5, alpha: 1), 0.7), cluster(.black, 0.3)])
        XCTAssertEqual(ring.hsb.h, NSColor(NitTheme.coral).hsb.h, accuracy: 0.02)
    }

    func testAGreyCoverWithOneAccentUsesThatAccent() {
        let red = NSColor(srgbRed: 0.9, green: 0.1, blue: 0.15, alpha: 1)
        let ring = CoverPalette.contrast(for: [cluster(.white, 0.6), cluster(.black, 0.3), cluster(red, 0.1)])
        XCTAssertEqual(ring.hsb.h, red.hsb.h, accuracy: 0.02)
    }
}
