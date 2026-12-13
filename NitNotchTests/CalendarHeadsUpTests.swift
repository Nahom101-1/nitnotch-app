//
//  CalendarHeadsUpTests.swift
//  NitNotchTests
//

import AppKit
import XCTest
@testable import NitNotch

final class CalendarHeadsUpTests: XCTestCase {
    func testFindsMeetingLinksWhereverTheInvitePutThem() {
        XCTAssertEqual(MeetingLink.find(url: URL(string: "https://us02web.zoom.us/j/123456?pwd=x"), location: nil, notes: nil)?.service, "Zoom")
        XCTAssertEqual(MeetingLink.find(url: nil, location: "https://meet.google.com/abc-defg-hij", notes: nil)?.service, "Google Meet")
        let notes = "Agenda: https://docs.google.com/doc/1\nJoin: https://teams.microsoft.com/l/meetup-join/19%3ameeting"
        XCTAssertEqual(MeetingLink.find(url: nil, location: "Room 4", notes: notes)?.service, "Teams")
    }

    func testOrdinaryLinksAreNotMeetings() {
        XCTAssertNil(MeetingLink.find(url: URL(string: "https://zoom.us/pricing"), location: nil,
                                      notes: "See https://docs.google.com/document/d/1"))
    }

    private func event(_ id: String, startsIn minutes: Double, allDay: Bool = false,
                       attendance: AttendanceStatus = .accepted, now: Date) -> EventModel {
        EventModel(id: id, start: now.addingTimeInterval(minutes * 60), end: now.addingTimeInterval(minutes * 60 + 1800),
                   title: id, location: nil, notes: nil, url: nil, isAllDay: allDay, type: .event(attendance),
                   calendar: CalendarModel(id: "c", account: "a", title: "Work", color: .systemBlue, isSubscribed: false, isReminder: false))
    }

    func testOnlyUpcomingTimedAcceptedEventsAreDue() {
        let now = Date()
        let events = [
            event("soon", startsIn: 4, now: now), event("later", startsIn: 30, now: now),
            event("started", startsIn: -1, now: now), event("allday", startsIn: 3, allDay: true, now: now),
            event("declined", startsIn: 3, attendance: .declined, now: now),
        ]
        let due = UpcomingEvents.due(events, now: now, leadMinutes: 5, announced: [])
        XCTAssertEqual(due.map(\.id), ["soon"])
        XCTAssertTrue(UpcomingEvents.due(events, now: now, leadMinutes: 5, announced: [UpcomingEvents.key(due[0])]).isEmpty,
                      "announced once")
        XCTAssertEqual(UpcomingEvents.countdown(to: now.addingTimeInterval(200), from: now), "in 4 min")
    }
}

final class NowLineTests: XCTestCase {
    private func event(_ id: String, _ startHour: Int, _ endHour: Int, on day: Date, allDay: Bool = false) -> EventModel {
        let start = Calendar.current.date(bySettingHour: startHour, minute: 0, second: 0, of: day)!
        let end = Calendar.current.date(bySettingHour: endHour, minute: 0, second: 0, of: day)!
        return EventModel(id: id, start: start, end: end, title: id, location: nil, notes: nil, url: nil, isAllDay: allDay,
                          type: .event(.accepted),
                          calendar: CalendarModel(id: "c", account: "a", title: "Work", color: .systemBlue, isSubscribed: false, isReminder: false))
    }

    func testLineSitsBeforeTheNextEvent() {
        let day = Date()
        let noon = Calendar.current.date(bySettingHour: 12, minute: 30, second: 0, of: day)!
        let events = [event("all", 0, 23, on: day, allDay: true), event("a", 9, 10, on: day), event("b", 14, 15, on: day)]
        XCTAssertEqual(EventListView.nowIndex(in: events, at: noon), 2)
    }

    func testNoLineBeforeTheDayStartsOrOnOtherDays() {
        let day = Date()
        let early = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: day)!
        let events = [event("a", 9, 10, on: day)]
        XCTAssertNil(EventListView.nowIndex(in: events, at: early), "nothing has passed yet")
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: day)!
        XCTAssertNil(EventListView.nowIndex(in: [event("t", 9, 10, on: tomorrow)], at: early))
    }

    func testLineAtTheEndWhenEverythingIsOver() {
        let day = Date()
        let late = Calendar.current.date(bySettingHour: 22, minute: 0, second: 0, of: day)!
        XCTAssertEqual(EventListView.nowIndex(in: [event("a", 9, 10, on: day)], at: late), 1)
    }
}
