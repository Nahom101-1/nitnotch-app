//
//  LicenceTests.swift
//  NitNotchTests
//
//  The app ships its licence agreement and the third-party notices (whose licences
//  require them) as resources, and About shows them.
//

import XCTest
@testable import NitNotch

final class LicenceTests: XCTestCase {
    func testLicenceAgreementShipsInTheApp() throws {
        let text = try XCTUnwrap(LicenceFile.agreement.text)
        XCTAssertTrue(text.contains("END-USER LICENCE AGREEMENT"))
        XCTAssertTrue(text.contains("Nahom Berhane Admasu"))
    }

    func testThirdPartyNoticesCoverEveryPackage() throws {
        let text = try XCTUnwrap(LicenceFile.thirdParty.text)
        for name in ["MediaRemoteAdapter", "Defaults", "KeyboardShortcuts", "LaunchAtLogin-Modern", "MacroVisionKit",
                     "Pow", "SkyLightWindow", "swift-collections", "swiftui-introspect", "AsyncXPCConnection", "TelemetryDeck", "Sparkle",
                     "Instrument Serif", "DM Mono"] {
            XCTAssertTrue(text.contains(name), "\(name) is missing from THIRD_PARTY_LICENSES")
        }
    }

    func testNoticeShipsInTheApp() throws {
        let text = try XCTUnwrap(LicenceFile.notice.text)
        XCTAssertTrue(text.contains("All rights reserved"))
    }
}
