//
//  CalendarServiceProviding.swift
//  NitNotch
//
//  Reads calendars, events and dated reminders from EventKit. One store for the whole app:
//  every EKEventStore loads and watches the calendar database on its own.
//

@preconcurrency import EventKit
import Foundation

final class CalendarService: @unchecked Sendable {
    static let shared = CalendarService()

    private let store = EKEventStore()

    func requestAccess(to type: EKEntityType) async throws -> Bool {
        type == .reminder ? try await store.requestFullAccessToReminders() : try await store.requestFullAccessToEvents()
    }

    static func hasAccess(to type: EKEntityType) -> Bool {
        EKEventStore.authorizationStatus(for: type) == .fullAccess
    }

    /// Event calendars and reminder lists the user has allowed access to.
    func calendars() -> [CalendarModel] {
        [EKEntityType.event, .reminder].filter(Self.hasAccess).flatMap { store.calendars(for: $0) }.map(CalendarModel.init)
    }

    /// Events and reminders due between `start` and `end`, from the calendars with these IDs
    /// (all of them when `ids` is empty), sorted by start.
    func events(from start: Date, to end: Date, calendars ids: [String]) async -> [EventModel] {
        func chosen(_ type: EKEntityType) -> [EKCalendar] {
            store.calendars(for: type).filter { ids.isEmpty || ids.contains($0.calendarIdentifier) }
        }
        var events: [EventModel] = []
        if Self.hasAccess(to: .event), case let calendars = chosen(.event), !calendars.isEmpty {
            let predicate = store.predicateForEvents(withStart: start, end: end, calendars: calendars)
            events += store.events(matching: predicate).compactMap(EventModel.init)
        }
        if Self.hasAccess(to: .reminder), case let lists = chosen(.reminder), !lists.isEmpty {
            // Done and not done alike, by due date (EventKit's own date filters go by completion)
            events += await reminders(store.predicateForReminders(in: lists)).filter { $0.start >= start && $0.start <= end }
        }
        return events.sorted { $0.start < $1.start }
    }

    private func reminders(_ predicate: NSPredicate) async -> [EventModel] {
        await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { found in
                continuation.resume(returning: (found ?? []).compactMap(EventModel.init))
            }
        }
    }

    func setReminderCompleted(reminderID: String, completed: Bool) {
        guard let reminder = store.calendarItem(withIdentifier: reminderID) as? EKReminder else { return }
        reminder.isCompleted = completed
        try? store.save(reminder, commit: true)
    }
}

extension CalendarModel {
    init(_ calendar: EKCalendar) {
        let local: Set<EKSourceType> = [.local, .subscribed, .birthdays]
        self.init(id: calendar.calendarIdentifier,
                  account: local.contains(calendar.source.sourceType) ? "Other" : calendar.source.title,
                  title: calendar.title,
                  color: calendar.color,
                  isSubscribed: calendar.isSubscribed || calendar.source.isDelegate,
                  isReminder: calendar.allowedEntityTypes.contains(.reminder))
    }
}

extension EventModel {
    init?(_ event: EKEvent) {
        guard let calendar = event.calendar, let start = event.startDate, let end = event.endDate else { return nil }
        // An event spanning whole days without being marked all-day still reads as one
        let day = Calendar.current
        let wholeDays = start == day.startOfDay(for: start) && end == day.dateInterval(of: .day, for: end)?.end
        let type: EventType
        if event.birthdayContactIdentifier != nil {
            type = .birthday
        } else {
            switch event.attendees?.first(where: \.isCurrentUser)?.participantStatus {
            case .accepted: type = .event(.accepted)
            case .tentative: type = .event(.maybe)
            case .declined: type = .event(.declined)
            case .pending: type = .event(.pending)
            default: type = .event(.unknown)
            }
        }
        self.init(id: event.calendarItemIdentifier, start: start, end: end, title: event.title ?? "",
                  location: event.location, notes: event.notes, url: event.url,
                  isAllDay: event.isAllDay || wholeDays, type: type, calendar: CalendarModel(calendar),
                  isRecurring: event.hasRecurrenceRules || event.isDetached)
    }

    init?(_ reminder: EKReminder) {
        guard let calendar = reminder.calendar, let due = reminder.dueDateComponents,
              let date = Calendar.current.date(from: due) else { return nil }
        self.init(id: reminder.calendarItemIdentifier, start: date,
                  end: Calendar.current.dateInterval(of: .day, for: date)?.end ?? date,
                  title: reminder.title ?? "", location: reminder.location, notes: reminder.notes, url: reminder.url,
                  isAllDay: due.hour == nil, type: .reminder(completed: reminder.isCompleted),
                  calendar: CalendarModel(calendar), isRecurring: reminder.hasRecurrenceRules)
    }
}
