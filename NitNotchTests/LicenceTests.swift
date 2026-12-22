//
//  LicenceTests.swift
//  NitNotchTests
//
//  The app ships its licence (GPL-3.0) and the third-party notices (whose licences
//  require them) as resources, and About shows them.
//

import XCTest
@testable import NitNotch

final class LicenceTests: XCTestCase {
    func testLicenceShipsInTheApp() throws {
        let text = try XCTUnwrap(LicenceFile.licence.text)
        XCTAssertTrue(text.contains("GNU GENERAL PUBLIC LICENSE"))
        XCTAssertTrue(text.contains("Version 3, 29 June 2007"))
    }

    func testThirdPartyNoticesCoverEveryPackage() throws {
        let text = try XCTUnwrap(LicenceFile.thirdParty.text)
        for name in ["MediaRemoteAdapter", "Defaults", "KeyboardShortcuts", "LaunchAtLogin-Modern", "MacroVisionKit",
                     "Pow", "SkyLightWindow", "swift-collections", "swiftui-introspect", "TelemetryDeck", "Sparkle",
                     "Instrument Serif", "DM Mono"] {
            XCTAssertTrue(text.contains(name), "\(name) is missing from THIRD_PARTY_LICENSES")
        }
    }

    func testNoticeShipsInTheApp() throws {
        let text = try XCTUnwrap(LicenceFile.notice.text)
        XCTAssertTrue(text.contains("Nahom Berhane Admasu"))
        XCTAssertTrue(text.contains("GNU General Public License"))
    }
}
