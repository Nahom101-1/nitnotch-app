//
//  CalendarView.swift
//  NitNotch
//
//  Created by Harsh Vardhan  Goswami  on 08/09/24.
//  Restyled for NitNotch: serif month, mono days and times, in the notch's ink.
//

import Defaults
import SwiftUI

/// The Calendar tab: the month and a week to pick a day from on the left, that day's
/// events and reminders filling the right.
struct CalendarView: View {
    @EnvironmentObject var vm: NotchViewModel
    @ObservedObject private var calendarManager = CalendarManager.shared
    @ObservedObject private var music = MusicManager.shared
    @State private var selectedDate = Date()

    var body: some View {
        let ink = music.ink
        HStack(alignment: .top, spacing: NitTheme.Space.l) {
            VStack(alignment: .leading, spacing: NitTheme.Space.s) {
                HStack(alignment: .firstTextBaseline) {
                    Text(selectedDate.formatted(.dateTime.month(.wide)))
                        .font(NitTheme.titleSerif(22))
                        .foregroundStyle(ink.primaryText)
                    Text(selectedDate.formatted(.dateTime.year()))
                        .font(NitTheme.mono(NitTheme.Size.caption))
                        .foregroundStyle(ink.secondaryText)
                    Spacer(minLength: 0)
                    weekButton("chevron.left", by: -1)
                    weekButton("chevron.right", by: 1)
                }
                WeekStrip(selectedDate: $selectedDate)
                if !Calendar.current.isDateInToday(selectedDate) {
                    Button("Today") { selectedDate = Date() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(ink.accent)
                }
            }
            .frame(width: 196)

            Group {
                if EventListView.filteredEvents(events: calendarManager.events).isEmpty {
                    EmptyEventsView(selectedDate: selectedDate)
                } else {
                    EventListView(events: calendarManager.events)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.top, NitTheme.Space.xs)
        .onChange(of: selectedDate) {
            Task { await calendarManager.updateCurrentDate(selectedDate) }
        }
        .onChange(of: vm.notchState) { _, _ in
            selectedDate = Date()
        }
        .onAppear {
            Task { await calendarManager.updateCurrentDate(Date()) }
            selectedDate = Date()
        }
    }

    private func weekButton(_ symbol: String, by weeks: Int) -> some View {
        Button {
            selectedDate = Calendar.current.date(byAdding: .weekOfYear, value: weeks, to: selectedDate) ?? selectedDate
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(music.ink.secondaryText)
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(weeks < 0 ? "Previous week" : "Next week")
    }
}

/// Seven days of the selected date's week; today is marked, the selection is filled.
struct WeekStrip: View {
    @Binding var selectedDate: Date
    @ObservedObject private var music = MusicManager.shared

    static func days(around date: Date, calendar: Calendar = .current) -> [Date] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return [date] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: week.start) }
    }

    var body: some View {
        let ink = music.ink
        HStack(spacing: 0) {
            ForEach(Self.days(around: selectedDate), id: \.self) { day in
                let selected = Calendar.current.isDate(day, inSameDayAs: selectedDate)
                let today = Calendar.current.isDateInToday(day)
                Button { selectedDate = day } label: {
                    VStack(spacing: 3) {
                        Text(day.formatted(.dateTime.weekday(.narrow)))
                            .font(NitTheme.mono(9))
                            .foregroundStyle(ink.secondaryText)
                        Text(day.formatted(.dateTime.day()))
                            .font(.system(size: 13, weight: selected || today ? .bold : .medium))
                            .monospacedDigit()
                            .foregroundStyle(selected ? ink.onAccent : today ? ink.accent : ink.primaryText)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(selected ? ink.accent : .clear))
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
            }
        }
        .animation(NitMotion.quick, value: selectedDate)
    }
}

struct EmptyEventsView: View {
    let selectedDate: Date
    @ObservedObject private var music = MusicManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: NitTheme.Space.xs) {
            Text(Calendar.current.isDateInToday(selectedDate) ? "Nothing on today." : "Nothing planned.")
                .font(NitTheme.titleSerif(NitTheme.Size.heading))
                .foregroundStyle(music.ink.primaryText)
            Text("Free time")
                .nitLabel(music.ink.secondaryText)
        }
        .padding(.top, NitTheme.Space.m)
    }
}

struct EventListView: View {
    @Environment(\.openURL) private var openURL
    @ObservedObject private var calendarManager = CalendarManager.shared
    @ObservedObject private var music = MusicManager.shared
    let events: [EventModel]
    @Default(.autoScrollToNextEvent) private var autoScrollToNextEvent
    @Default(.showFullEventTitles) private var showFullEventTitles


    static func filteredEvents(events: [EventModel]) -> [EventModel] {
        events.filter { event in
            if event.type.isReminder {
                if case .reminder(let completed) = event.type {
                    return !completed || !Defaults[.hideCompletedReminders]
                }
            }
            // Filter out all-day events if setting is enabled
            if event.isAllDay && Defaults[.hideAllDayEvents] {
                return false
            }
            return true
        }
    }

    private var filteredEvents: [EventModel] {
        Self.filteredEvents(events: events)
    }

    private func scrollToRelevantEvent(proxy: ScrollViewProxy) {
        let now = Date()
        // Determine a single target using preferred search order:
        // 1) first non-all-day upcoming/in-progress event
        // 2) first all-day event
        // 3) last event (fallback)
        let nonAllDayUpcoming = filteredEvents.first(where: { !$0.isAllDay && $0.end > now })
        let firstAllDay = filteredEvents.first(where: { $0.isAllDay })
        let lastEvent = filteredEvents.last
        guard let target = nonAllDayUpcoming ?? firstAllDay ?? lastEvent else { return }

        Task { @MainActor in
            withTransaction(Transaction(animation: nil)) {
                proxy.scrollTo(target.id, anchor: .top)
            }
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                ForEach(filteredEvents) { event in
                    Button(action: {
                        if let url = event.calendarAppURL() {
                            openURL(url)
                        }
                    }) {
                        eventRow(event)
                    }
                    .id(event.id)
                    .padding(.leading, -5)
                    .buttonStyle(PlainButtonStyle())
                    .listRowSeparator(.automatic)
                    .listRowSeparatorTint(music.ink.surface)
                    .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollIndicators(.never)
            .scrollContentBackground(.hidden)
            .background(Color.clear)
            .onAppear {
                scrollToRelevantEvent(proxy: proxy)
            }
            .onChange(of: filteredEvents) { _, _ in
                scrollToRelevantEvent(proxy: proxy)
            }
        }
        Spacer(minLength: 0)
    }

    private func eventRow(_ event: EventModel) -> some View {
        let ink = music.ink
        if event.type.isReminder {
            let isCompleted: Bool
            if case .reminder(let completed) = event.type {
                isCompleted = completed
            } else {
                isCompleted = false
            }
            return AnyView(
                HStack(spacing: 8) {
                    ReminderToggle(
                        isOn: Binding(
                            get: { isCompleted },
                            set: { newValue in
                                Task {
                                    await calendarManager.setReminderCompleted(
                                        reminderID: event.id, completed: newValue
                                    )
                                }
                            }
                        ),
                        color: Color(event.calendar.color)
                    )
                    .opacity(1.0)  // Ensure the toggle is always fully opaque
                    HStack {
                        Text(event.title)
                            .font(.system(size: NitTheme.Size.body))
                            .foregroundStyle(ink.primaryText)
                            .lineLimit(showFullEventTitles ? nil : 1)
                        Spacer(minLength: 0)
                        Group {
                            if event.isAllDay {
                                Text("All day")
                            } else {
                                Text(event.start, style: .time)
                            }
                        }
                        .font(NitTheme.mono(NitTheme.Size.caption))
                        .foregroundStyle(ink.secondaryText)
                        .lineLimit(1)
                    }
                    .opacity(
                        isCompleted
                            ? 0.4
                            : event.start < Date.now && Calendar.current.isDateInToday(event.start)
                                ? 0.6 : 1.0
                    )
                }
                .padding(.vertical, 4)
            )
        } else {
            return AnyView(
                HStack(alignment: .top, spacing: NitTheme.Space.s) {
                    Capsule()
                        .fill(Color(event.calendar.color))
                        .frame(width: 3)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title)
                            .font(.system(size: NitTheme.Size.body, weight: .medium))
                            .foregroundStyle(ink.primaryText)
                            .lineLimit(showFullEventTitles ? nil : 2)

                        if let location = event.location, !location.isEmpty {
                            Text(location)
                                .font(NitTheme.mono(NitTheme.Size.caption))
                                .foregroundStyle(ink.secondaryText)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    if let meeting = MeetingLink.find(in: event), event.eventStatus != .ended {
                        Button {
                            NSWorkspace.shared.open(meeting.url)
                        } label: {
                            Label("Join", systemImage: "video.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Capsule().fill(ink.accent.opacity(0.2)))
                                .foregroundStyle(ink.accent)
                        }
                        .buttonStyle(.plain)
                        .help("Join on \(meeting.service)")
                    }
                    VStack(alignment: .trailing, spacing: 2) {
                        if event.isAllDay {
                            Text("All day")
                                .foregroundStyle(ink.primaryText)
                                .lineLimit(1)
                        } else {
                            Text(event.start, style: .time)
                                .foregroundStyle(ink.primaryText)
                            Text(event.end, style: .time)
                                .foregroundStyle(ink.secondaryText)
                        }
                    }
                    .font(NitTheme.mono(NitTheme.Size.caption))
                    .frame(minWidth: 44, alignment: .trailing)
                }
                .opacity(
                    event.eventStatus == .ended && Calendar.current.isDateInToday(event.start)
                        ? 0.6 : 1.0)
            )
        }
    }
}

struct ReminderToggle: View {
    @Binding var isOn: Bool
    var color: Color

    var body: some View {
        Button(action: {
            isOn.toggle()
        }) {
            ZStack {
                // Outer ring
                Circle()
                    .strokeBorder(color, lineWidth: 2)
                    .frame(width: 14, height: 14)
                // Inner fill
                if isOn {
                    Circle()
                        .fill(color)
                        .frame(width: 8, height: 8)
                }
                Circle()
                    .fill(Color.black.opacity(0.001))
                    .frame(width: 14, height: 14)
            }
        }
        .buttonStyle(PlainButtonStyle())
        .padding(0)
        .accessibilityLabel(isOn ? "Mark as incomplete" : "Mark as complete")
    }
}

#Preview {
    CalendarView()
        .frame(width: 215, height: 130)
        .background(.black)
        .environmentObject(NotchViewModel())
}
