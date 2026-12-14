//
//  FestiveSeasonTests.swift
//  NitNotchTests
//

import Defaults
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
