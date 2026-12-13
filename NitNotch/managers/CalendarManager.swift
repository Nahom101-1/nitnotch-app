//
//  CalendarManager.swift
//  NitNotch
//
//  The calendar tab's data: the chosen day's events and reminders from the calendars the
//  user picked, kept current when anything changes in Calendar or Reminders.
//

import Defaults
import EventKit
import SwiftUI

@MainActor
final class CalendarManager: ObservableObject {
    static let shared = CalendarManager()

    /// The day shown (its start).
    @Published private(set) var currentWeekStartDate = Calendar.current.startOfDay(for: Date())
    @Published private(set) var events: [EventModel] = []
    @Published private(set) var eventCalendars: [CalendarModel] = []
    @Published private(set) var reminderLists: [CalendarModel] = []
    @Published private(set) var selectedCalendarIDs: Set<String> = []
    @Published private(set) var calendarAuthorizationStatus = EKEventStore.authorizationStatus(for: .event)
    @Published private(set) var reminderAuthorizationStatus = EKEventStore.authorizationStatus(for: .reminder)

    private let service = CalendarService.shared
    private var reloadTask: Task<Void, Never>?

    private init() {
        // Any change in Calendar or Reminders: new events, edits, calendars added or removed
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleReload() }
        }
        scheduleReload()
    }

    // MARK: - Access

    func checkCalendarAuthorization() async {
        calendarAuthorizationStatus = await authorize(.event)
        await reload()
    }

    func checkReminderAuthorization() async {
        reminderAuthorizationStatus = await authorize(.reminder)
        await reload()
    }

    private func authorize(_ type: EKEntityType) async -> EKAuthorizationStatus {
        if EKEventStore.authorizationStatus(for: type) == .notDetermined {
            _ = try? await service.requestAccess(to: type)
        }
        return EKEventStore.authorizationStatus(for: type)
    }

    // MARK: - Which calendars

    func getCalendarSelected(_ calendar: CalendarModel) -> Bool {
        selectedCalendarIDs.contains(calendar.id)
    }

    func setCalendarSelected(_ calendar: CalendarModel, isSelected: Bool) async {
        var ids = selectedCalendarIDs
        if isSelected { ids.insert(calendar.id) } else { ids.remove(calendar.id) }
        let all = Set((eventCalendars + reminderLists).map(\.id))
        Defaults[.calendarSelectionState] = ids == all ? .all : .selected(ids)
        applySelection()
        await loadEvents()
    }

    private func applySelection() {
        let all = Set((eventCalendars + reminderLists).map(\.id))
        switch Defaults[.calendarSelectionState] {
        case .all: selectedCalendarIDs = all
        // Calendars deleted since don't count
        case .selected(let ids): selectedCalendarIDs = ids.intersection(all)
        }
    }

    // MARK: - Events

    func updateCurrentDate(_ date: Date) async {
        currentWeekStartDate = Calendar.current.startOfDay(for: date)
        await loadEvents()
    }

    func setReminderCompleted(reminderID: String, completed: Bool) async {
        service.setReminderCompleted(reminderID: reminderID, completed: completed)
        await loadEvents()
    }

    /// Change notifications come in bursts; reload once per burst.
    private func scheduleReload() {
        reloadTask?.cancel()
        reloadTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await self?.reload()
        }
    }

    private func reload() async {
        calendarAuthorizationStatus = EKEventStore.authorizationStatus(for: .event)
        reminderAuthorizationStatus = EKEventStore.authorizationStatus(for: .reminder)
        let calendars = service.calendars()
        eventCalendars = calendars.filter { !$0.isReminder }
        reminderLists = calendars.filter(\.isReminder)
        applySelection()
        await loadEvents()
    }

    private func loadEvents() async {
        // Nothing picked means nothing shown, not everything
        guard !selectedCalendarIDs.isEmpty else {
            events = []
            return
        }
        let day = currentWeekStartDate
        let next = Calendar.current.date(byAdding: .day, value: 1, to: day) ?? day
        let loaded = await service.events(from: day, to: next, calendars: Array(selectedCalendarIDs))
        // A slower load for a day the user has already left mustn't land
        if day == currentWeekStartDate, loaded != events { events = loaded }
    }
}
