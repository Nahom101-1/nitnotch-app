//
//  NotchGeometryTests.swift
//  NitNotchTests
//
//  Screens recorded from real Macs (points), plus a hole-punch screen like the OLED MacBook Pro's.
//

import SwiftUI
import XCTest
@testable import NitNotch

final class NotchGeometryTests: XCTestCase {
    private func screen(width: CGFloat, height: CGFloat, notch: CGFloat?, safeTop: CGFloat) -> DisplayShape {
        let frame = CGRect(x: 0, y: 0, width: width, height: height)
        guard let notch else { return DisplayShape.detect(frame: frame, safeTop: safeTop, auxLeft: nil, auxRight: nil) }
        let side = (width - notch) / 2
        return DisplayShape.detect(frame: frame, safeTop: safeTop,
                                   auxLeft: CGRect(x: 0, y: height - safeTop, width: side, height: safeTop),
                                   auxRight: CGRect(x: width - side, y: height - safeTop, width: side, height: safeTop))
    }

    func testFourteenInchMacBookProHasItsNotch() {
        let shape = screen(width: 1512, height: 982, notch: 185, safeTop: 32)
        guard case .notch(let rect) = shape else { return XCTFail("\(shape)") }
        XCTAssertEqual(rect.width, 185)
        let g = NotchGeometry.resolve(shape: shape, style: .automatic, screenWidth: 1512, menuBar: 37)
        XCTAssertEqual(g.kind, .hardwareNotch)
        XCTAssertEqual(g.size, CGSize(width: 189, height: 32))
    }

    func testHolePunchBecomesAFloatingPillAroundTheCamera() {
        let shape = screen(width: 1512, height: 982, notch: 28, safeTop: 32)
        guard case .cameraCutout = shape else { return XCTFail("\(shape)") }
        let g = NotchGeometry.resolve(shape: shape, style: .automatic, screenWidth: 1512, menuBar: 37)
        XCTAssertEqual(g.kind, .pill)
        XCTAssertEqual(g.topInset, 3)
        XCTAssertEqual(g.size.height, 31)
        XCTAssertGreaterThanOrEqual(g.size.width, 28 + 2 * 31, "the camera sits inside the pill")
    }

    func testNotchlessMacsGetANotchSizedLikeAMacBooks() {
        // MacBook Neo / older Air: 1470 pt wide, 24 pt menu bar
        let neo = NotchGeometry.resolve(shape: .none, style: .automatic, screenWidth: 1470, menuBar: 24)
        XCTAssertEqual(neo.kind, .matchedNotch)
        XCTAssertEqual(neo.size, CGSize(width: 184, height: 24))
        XCTAssertEqual(neo.topInset, 0)
        // A 27" display at 2560 pt stays within a believable notch width
        XCTAssertEqual(NotchGeometry.resolve(shape: .none, style: .automatic, screenWidth: 2560, menuBar: 25).size.width, 240)
    }

    func testStyleOverrides() {
        let notch = screen(width: 1512, height: 982, notch: 185, safeTop: 32)
        XCTAssertEqual(NotchGeometry.resolve(shape: notch, style: .pill, screenWidth: 1512, menuBar: 37).kind, .pill)
        XCTAssertEqual(NotchGeometry.resolve(shape: .none, style: .pill, screenWidth: 1920, menuBar: 25).kind, .pill)
        let cutout = screen(width: 1512, height: 982, notch: 28, safeTop: 32)
        XCTAssertEqual(NotchGeometry.resolve(shape: cutout, style: .notch, screenWidth: 1512, menuBar: 37).kind, .matchedNotch)
    }

    func testHiddenMenuBarAndFineTune() {
        XCTAssertEqual(NotchGeometry.resolve(shape: .none, style: .automatic, screenWidth: 1470, menuBar: 0).size.height, 24)
        XCTAssertEqual(NotchGeometry.resolve(shape: .none, style: .automatic, screenWidth: 1470, menuBar: 24, adjust: 9).size.height, 28,
                       "fine-tune is capped at 4 pt")
    }

    func testCutoutWithoutAuxiliaryAreasIsACamera() {
        guard case .cameraCutout = screen(width: 1512, height: 982, notch: nil, safeTop: 32) else { return XCTFail() }
    }
}

final class GlassLookTests: XCTestCase {
    func testSolidHasNoGlass() {
        XCTAssertNil(GlassLook.look(.solid, strength: 1))
    }

    func testClearerMaterialsDarkenLessButNeverTooLittle() {
        let smoked = GlassLook.look(.smoked, strength: 0.5)!.darkening
        let glass = GlassLook.look(.glass, strength: 0.5)!.darkening
        let clear = GlassLook.look(.clear, strength: 1)!.darkening
        XCTAssertGreaterThan(smoked, glass)
        XCTAssertGreaterThan(glass, clear)
        XCTAssertGreaterThanOrEqual(clear, GlassLook.minimumDarkening)
        XCTAssertTrue(GlassLook.look(.clear, strength: 0)!.clearGlass)
    }

    func testTheClosedNotchIsDarkerForItsSmallGlyphs() {
        XCTAssertGreaterThan(GlassLook.look(.glass, strength: 0.5, closed: true)!.darkening,
                             GlassLook.look(.glass, strength: 0.5)!.darkening)
    }
}

final class GlassFadeTests: XCTestCase {
    private func opacity(_ stop: Gradient.Stop) -> Double {
        Double(NSColor(stop.color).usingColorSpace(.deviceRGB)?.alphaComponent ?? -1)
    }

    func testBlackAtTheTopAlmostClearAtTheBottom() {
        let look = GlassLook.look(.glass, strength: 0.5)!
        let stops = NotchGlass.fade(look, solidUntil: 0.2)
        XCTAssertEqual(opacity(stops.first!), 1, accuracy: 0.001)
        XCTAssertEqual(opacity(stops.first(where: { $0.location >= 0.2 })!), 1, accuracy: 0.001, "black through the camera band")
        XCTAssertLessThan(opacity(stops.last!), 0.15, "the bottom edge is almost see-through")
        let levels = stops.map(opacity)
        XCTAssertEqual(levels, levels.sorted(by: >), "it only ever gets clearer going down")
    }
}
