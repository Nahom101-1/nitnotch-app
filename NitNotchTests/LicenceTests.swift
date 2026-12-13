//
//  LicenceTests.swift
//  NitNotchTests
//
//  GPL-3.0 requires every copy to carry the licence; the app ships it and the
//  third-party notices as resources, and About shows them.
//

import XCTest
@testable import NitNotch

final class LicenceTests: XCTestCase {
    func testGPLShipsInTheApp() throws {
        let text = try XCTUnwrap(LicenceFile.gpl.text)
        XCTAssertTrue(text.contains("GNU GENERAL PUBLIC LICENSE"))
        XCTAssertTrue(text.contains("Version 3"))
    }

    func testThirdPartyNoticesCoverEveryPackage() throws {
        let text = try XCTUnwrap(LicenceFile.thirdParty.text)
        for name in ["MediaRemoteAdapter", "Defaults", "KeyboardShortcuts", "LaunchAtLogin-Modern", "MacroVisionKit",
                     "Pow", "SkyLightWindow", "swift-collections", "swiftui-introspect", "AsyncXPCConnection", "TelemetryDeck", "Sparkle",
                     "Instrument Serif", "DM Mono"] {
            XCTAssertTrue(text.contains(name), "\(name) is missing from THIRD_PARTY_LICENSES")
        }
    }

    func testModificationNoticeShipsInTheApp() throws {
        let text = try XCTUnwrap(LicenceFile.notice.text)
        XCTAssertTrue(text.contains("modified version of Boring Notch"))
    }
}
