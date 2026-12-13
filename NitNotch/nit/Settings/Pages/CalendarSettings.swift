//
//  CalendarSettings.swift
//  NitNotch
//

import Defaults
import EventKit
import SwiftUI

struct CalendarSettings: View {
    @ObservedObject private var calendarManager = CalendarManager.shared
    @Default(.showCalendar) var showCalendar

    var body: some View {
        SettingsPage(title: "Calendar", symbol: "calendar",
                     subtitle: "Today's events and reminders in the notch.", tint: .red) {
            Section {
                Defaults.Toggle("Show calendar", key: .showCalendar)
                Picker("Heads-up before events", selection: Binding(get: { Defaults[.meetingHeadsUp] },
                                                                     set: { Defaults[.meetingHeadsUp] = $0 })) {
                    Text("Off").tag(0)
                    ForEach([1, 2, 5, 10, 15], id: \.self) { Text("\($0) min").tag($0) }
                }
                Defaults.Toggle(key: .checkCameraBeforeCalls) {
                    Text("Check camera before video calls")
                    Text("Clicking a meeting heads-up first shows your camera and how you're lit, then Join.")
                }
            }
            Section("Calendars") {
                if calendarManager.calendarAuthorizationStatus != .fullAccess {
                    accessDenied("Calendar", pane: "Privacy_Calendars")
                } else {
                    selectionToggles(calendarManager.eventCalendars)
                }
            }
            Section("Reminder lists") {
                if calendarManager.reminderAuthorizationStatus != .fullAccess {
                    accessDenied("Reminders", pane: "Privacy_Reminders")
                } else {
                    selectionToggles(calendarManager.reminderLists)
                }
            }
            MoreOptions("calendar") {
                Section {
                    Defaults.Toggle("Hide completed reminders", key: .hideCompletedReminders)
                    Defaults.Toggle("Hide all-day events", key: .hideAllDayEvents)
                    Defaults.Toggle("Scroll to the next event", key: .autoScrollToNextEvent)
                    Defaults.Toggle("Always show full event titles", key: .showFullEventTitles)
                }
            }
        }
        .onAppear {
            Task {
                await calendarManager.checkCalendarAuthorization()
                await calendarManager.checkReminderAuthorization()
            }
        }
    }

    private func selectionToggles(_ calendars: [CalendarModel]) -> some View {
        ForEach(calendars, id: \.id) { calendar in
            Toggle(calendar.title, isOn: Binding(
                get: { calendarManager.getCalendarSelected(calendar) },
                set: { selected in
                    Task { await calendarManager.setCalendarSelected(calendar, isSelected: selected) }
                }
            ))
            .tint(lighterColor(from: calendar.color))
            .disabled(!showCalendar)
        }
    }

    private func accessDenied(_ name: String, pane: String) -> some View {
        HStack {
            Text("\(name) access is off.")
                .foregroundStyle(.secondary)
            Spacer()
            Button("Open System Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
                    NSWorkspace.shared.open(url)
                }
            }
            .nitGlassButton()
        }
    }
}

func lighterColor(from nsColor: NSColor, amount: CGFloat = 0.14) -> Color {
    let srgb = nsColor.usingColorSpace(.sRGB) ?? nsColor
    var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
    srgb.getRed(&r, green: &g, blue: &b, alpha: &a)
    func lighten(_ c: CGFloat) -> CGFloat { min(max(c + (1 - c) * amount, 0), 1) }
    return Color(red: Double(lighten(r)), green: Double(lighten(g)), blue: Double(lighten(b)), opacity: Double(a))
}
