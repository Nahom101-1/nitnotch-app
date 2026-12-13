//
//  EventModel.swift
//  NitNotch
//
//  One calendar event or dated reminder, as the notch shows it.
//

import Foundation

enum AttendanceStatus: Equatable {
    case accepted, maybe, pending, declined, unknown
}

enum EventType: Equatable {
    case event(AttendanceStatus)
    case birthday
    case reminder(completed: Bool)

    var isReminder: Bool {
        if case .reminder = self { return true }
        return false
    }
}

enum EventStatus: Equatable {
    case upcoming, inProgress, ended
}

struct EventModel: Equatable, Identifiable {
    let id: String
    let start: Date
    let end: Date
    let title: String
    let location: String?
    let notes: String?
    let url: URL?
    let isAllDay: Bool
    let type: EventType
    let calendar: CalendarModel
    /// Repeats; Calendar needs the occurrence's date to open the right one.
    var isRecurring = false

    func eventStatus(at now: Date = Date()) -> EventStatus {
        if start > now { return .upcoming }
        return end > now ? .inProgress : .ended
    }

    var eventStatus: EventStatus { eventStatus() }

    /// Opens the event in Calendar, or the reminder in Reminders.
    func calendarAppURL() -> URL? {
        guard let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return nil }
        if type.isReminder { return URL(string: "x-apple-reminderkit://remcdreminder/\(encoded)") }
        var occurrence = ""
        if isRecurring {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ssZ"
            if !isAllDay { formatter.timeZone = TimeZone(secondsFromGMT: 0) }
            occurrence = "/" + formatter.string(from: start)
        }
        return URL(string: "ical://ekevent\(occurrence)/\(encoded)?method=show&options=more")
    }
}
