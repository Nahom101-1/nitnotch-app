//
//  UpcomingEvents.swift
//  NitNotch
//
//  A few minutes before an event, the closed notch says what's coming and when; if the
//  invite has a video-call link, clicking the notch joins it. Each event is announced
//  once, only from the calendars shown in the notch, and never for declined events.
//

import AppKit
import Defaults
import EventKit

extension Defaults.Keys {
    /// Minutes of warning before an event; 0 turns it off.
    static let meetingHeadsUp = Key<Int>("meetingHeadsUp", default: 5)
}

@MainActor
final class UpcomingEvents {
    static let shared = UpcomingEvents()

    private let service = CalendarService.shared
    /// Announced events and when they start; forgotten an hour after they began.
    private var announced: [String: Date] = [:]
    private var task: Task<Void, Never>?

    private init() {}

    func start() {
        task?.cancel()
        task = Task { [weak self] in
            while !Task.isCancelled {
                if !NitRuntime.shared.isDisplayAsleep { await self?.check() }
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    private func check() async {
        let lead = Defaults[.meetingHeadsUp]
        guard lead > 0, Defaults[.showCalendar], EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }
        let now = Date()
        let calendars = Array(CalendarManager.shared.selectedCalendarIDs)
        let events = await service.events(from: now, to: now.addingTimeInterval(TimeInterval(lead * 60 + 60)), calendars: calendars)
        for event in Self.due(events, now: now, leadMinutes: lead, announced: Set(announced.keys)) {
            announced[Self.key(event)] = event.start
            announce(event, now: now)
        }
        // Past events can't come up again; forgetting them keeps this small without repeats
        announced = announced.filter { now.timeIntervalSince($0.value) < 3600 }
    }

    nonisolated static func key(_ event: EventModel) -> String { "\(event.id)@\(event.start.timeIntervalSince1970)" }

    /// Timed events (not all-day, not declined, not reminders) starting within the lead time.
    nonisolated static func due(_ events: [EventModel], now: Date, leadMinutes: Int, announced: Set<String>) -> [EventModel] {
        events.filter { event in
            guard case .event(let attendance) = event.type, attendance != .declined, !event.isAllDay else { return false }
            let until = event.start.timeIntervalSince(now)
            return until > 0 && until <= TimeInterval(leadMinutes * 60) && !announced.contains(key(event))
        }
    }

    /// "in 4 min", "now".
    nonisolated static func countdown(to start: Date, from now: Date) -> String {
        let minutes = Int((start.timeIntervalSince(now) / 60).rounded(.up))
        return minutes <= 0 ? "now" : "in \(minutes) min"
    }

    private func announce(_ event: EventModel, now: Date) {
        let meeting = MeetingLink.find(in: event)
        let detail = [Self.countdown(to: event.start, from: now), meeting?.service].compactMap { $0 }.joined(separator: " · ")
        let until = event.start.timeIntervalSince(now)
        PingCenter.shared.post(title: event.title, detail: detail, status: .info, prominent: true,
                               link: meeting?.url ?? event.calendarAppURL(),
                               duration: min(max(until + 60, 20), 600),
                               tag: "event-\(event.id)", badge: meeting == nil ? "Soon" : "Join",
                               callCheck: meeting != nil)
    }
}
