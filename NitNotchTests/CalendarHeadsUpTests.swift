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
                   calendar: CalendarModel(id: "c", account: "a", title: "Work", color: .systemBlue, isSubscribed: false, isReminder: false),
                   participants: [], timeZone: nil, hasRecurrenceRules: false, priority: nil)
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
