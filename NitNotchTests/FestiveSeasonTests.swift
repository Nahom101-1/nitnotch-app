//
//  FestiveSeasonTests.swift
//  NitNotchTests
//

import AppKit
import Defaults
import SwiftUI
import XCTest
@testable import NitNotch

final class FestiveSeasonTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Oslo")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    override func tearDown() {
        Defaults.reset(.lastSleighDay, .christmasTheme)
        super.tearDown()
    }

    func testTheSeasonRunsFromTheFirstOfDecemberToTwelfthNight() {
        XCTAssertFalse(FestiveSeason.isActive(on: date(2026, 11, 30, hour: 23), calendar: calendar))
        XCTAssertTrue(FestiveSeason.isActive(on: date(2026, 12, 1, hour: 0), calendar: calendar))
        XCTAssertTrue(FestiveSeason.isActive(on: date(2026, 12, 31), calendar: calendar))
        XCTAssertTrue(FestiveSeason.isActive(on: date(2027, 1, 1), calendar: calendar), "carries over the new year")
        XCTAssertTrue(FestiveSeason.isActive(on: date(2027, 1, 6, hour: 23), calendar: calendar))
        XCTAssertFalse(FestiveSeason.isActive(on: date(2027, 1, 7, hour: 0), calendar: calendar))
        XCTAssertFalse(FestiveSeason.isActive(on: date(2027, 7, 14), calendar: calendar))
    }

    func testTurningItOffHidesItInSeason() {
        XCTAssertTrue(FestiveSeason.showsNow(enabled: true, date: date(2026, 12, 14)))
        XCTAssertFalse(FestiveSeason.showsNow(enabled: false, date: date(2026, 12, 14)))
        XCTAssertFalse(FestiveSeason.showsNow(enabled: true, date: date(2027, 3, 1)))
    }

    func testOnlyChristmasEveAndDayGreet() {
        XCTAssertFalse(FestiveSeason.isChristmas(date(2026, 12, 23), calendar: calendar))
        XCTAssertTrue(FestiveSeason.isChristmas(date(2026, 12, 24), calendar: calendar))
        XCTAssertTrue(FestiveSeason.isChristmas(date(2026, 12, 25), calendar: calendar))
        XCTAssertFalse(FestiveSeason.isChristmas(date(2026, 12, 26), calendar: calendar))
    }

    func testTheSleighFliesOnceADay() {
        Defaults.reset(.lastSleighDay)
        XCTAssertTrue(FestiveSeason.claimDay(.lastSleighDay, date: date(2026, 12, 14, hour: 9), calendar: calendar))
        XCTAssertFalse(FestiveSeason.claimDay(.lastSleighDay, date: date(2026, 12, 14, hour: 18), calendar: calendar))
        XCTAssertTrue(FestiveSeason.claimDay(.lastSleighDay, date: date(2026, 12, 15, hour: 8), calendar: calendar))
    }
}

final class FestiveCountdownTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Oslo")!
        return calendar
    }()

    private func countdown(_ month: Int, _ day: Int, year: Int = 2026) -> FestiveSeason.Countdown {
        FestiveSeason.countdown(on: calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!,
                                calendar: calendar)
    }

    func testCountsTheDaysToChristmas() {
        XCTAssertEqual(countdown(12, 14).short, "11 d")
        XCTAssertEqual(countdown(12, 14).title, "11 days to Christmas")
        XCTAssertEqual(countdown(12, 14).detail, "Friday 25 December")
        XCTAssertEqual(countdown(12, 1).short, "24 d")
    }

    func testChristmasEveAndDayHaveTheirOwnWords() {
        XCTAssertEqual(countdown(12, 24).title, "Christmas Eve")
        XCTAssertEqual(countdown(12, 25).title, "Merry Christmas")
    }

    func testAfterChristmasItLooksToTheNewYear() {
        XCTAssertEqual(countdown(12, 28).detail, "4 days to 2027")
        XCTAssertEqual(countdown(1, 3, year: 2027).title, "Happy New Year")
    }
}

/// Renders the Christmas drawings to PNGs for a look by eye; set FESTIVE_RENDER_DIR to keep them.
@MainActor
final class FestiveRenderTests: XCTestCase {
    func testRendersTheDecorations() throws {
        guard let dir = ProcessInfo.processInfo.environment["FESTIVE_RENDER_DIR"] else { throw XCTSkip("no render dir") }
        func save<V: View>(_ view: V, _ name: String, scale: CGFloat = 4) {
            let renderer = ImageRenderer(content: view)
            renderer.scale = scale
            guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                  let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
        let notch = NotchShape(topCornerRadius: 6, bottomCornerRadius: 14)
        save(ZStack(alignment: .top) {
            Color(white: 0.25)
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    ChristmasGlyph.Tree().frame(width: 22, height: 22)
                    Color.black.frame(width: 190)
                    ChristmasGlyph.Countdown().frame(width: 40, alignment: .trailing)
                }
                .frame(height: 34)
                .padding(.horizontal, 14)
                .background(Color.black)
                .clipShape(notch)
                .overlay(alignment: .bottom) {
                    ZStack(alignment: .top) {
                        Garland().padding(.horizontal, 12).padding(.top, 1)
                        SnowCap().fill(NitTheme.moon.opacity(0.9)).frame(height: 3).padding(.horizontal, 13)
                    }
                    .frame(height: Garland.height + 2, alignment: .top)
                    .offset(y: Garland.height + 1)
                }
            }
        }
        .frame(width: 360, height: 80), "closed")
        save(ZStack {
            Color.black
            SnowGlobe()
            Canvas { context, size in SleighFlight.draw(in: context, size: size, progress: 0.42, time: 1.4) }
        }
        .frame(width: 580, height: 200)
        .clipShape(NotchShape(topCornerRadius: 8, bottomCornerRadius: 24)), "open", scale: 2)
        save(ChristmasGlyph.Tree().frame(width: 60, height: 60).background(Color.black), "tree", scale: 6)
    }
}
