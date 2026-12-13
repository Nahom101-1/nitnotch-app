//
//  PaletteTests.swift
//  NitNotchTests
//

import AppKit
import XCTest
@testable import NitNotch

final class PaletteTests: XCTestCase {
    private let red = [ColorCluster(color: .systemRed, weight: 1)]

    func testMonochromeIgnoresTheCover() {
        XCTAssertEqual(CoverPalette.styled(clusters: red, mode: .monochrome), .neutral)
    }

    func testCoverModeFollowsTheCover() {
        XCTAssertEqual(CoverPalette.styled(clusters: red, mode: .cover), CoverPalette(clusters: red))
        XCTAssertNotEqual(CoverPalette.styled(clusters: red, mode: .cover), .neutral)
    }

    func testAccentModeIgnoresTheCover() {
        let blue = [ColorCluster(color: .systemBlue, weight: 1)]
        XCTAssertEqual(CoverPalette.styled(clusters: red, mode: .accent),
                       CoverPalette.styled(clusters: blue, mode: .accent))
    }

    func testEmptyCoverFallsBackToNeutral() {
        XCTAssertEqual(CoverPalette(clusters: []), .neutral)
    }
}
