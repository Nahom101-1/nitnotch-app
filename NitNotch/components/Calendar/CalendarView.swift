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

/// The day's events and reminders, scrolled to what's next, with a line at the time it is now.
struct EventListView: View {
    let events: [EventModel]

    @ObservedObject private var music = MusicManager.shared
    @Default(.autoScrollToNextEvent) private var autoScroll

    /// The events the settings allow (completed reminders and all-day events can be hidden).
    static func filteredEvents(events: [EventModel]) -> [EventModel] {
        events.filter { event in
            if case .reminder(let done) = event.type, done, Defaults[.hideCompletedReminders] { return false }
            return !(event.isAllDay && Defaults[.hideAllDayEvents])
        }
    }

    /// Where the "now" line goes: before the first timed event today that hasn't ended.
    nonisolated static func nowIndex(in events: [EventModel], at now: Date) -> Int? {
        guard let first = events.first, Calendar.current.isDate(first.start, inSameDayAs: now) else { return nil }
        let timed = events.indices.filter { !events[$0].isAllDay }
        guard timed.contains(where: { events[$0].end <= now }) else { return nil }
        return timed.first { events[$0].end > now } ?? events.endIndex
    }

    var body: some View {
        let shown = Self.filteredEvents(events: events)
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    TimelineView(.everyMinute) { context in
                        let now = Self.nowIndex(in: shown, at: context.date)
                        ForEach(Array(shown.enumerated()), id: \.element.id) { index, event in
                            if index == now { NowLine(ink: music.ink).id("now") }
                            EventRow(event: event, ink: music.ink, now: context.date)
                                .id(event.id)
                        }
                        if now == shown.endIndex { NowLine(ink: music.ink).id("now") }
                    }
                }
            }
            .scrollIndicators(.never)
            .onAppear { scroll(proxy, shown) }
            .onChange(of: shown) { _, new in scroll(proxy, new) }
        }
    }

    /// To the next timed event, else the first all-day one.
    private func scroll(_ proxy: ScrollViewProxy, _ shown: [EventModel]) {
        guard autoScroll else { return }
        let now = Date()
        guard let target = shown.first(where: { !$0.isAllDay && $0.end > now }) ?? shown.first(where: \.isAllDay) else { return }
        withTransaction(Transaction(animation: nil)) { proxy.scrollTo(target.id, anchor: .top) }
    }
}

/// A thin line marking the present among the day's events.
private struct NowLine: View {
    let ink: CoverPalette

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(ink.accent).frame(width: 6, height: 6)
            Rectangle().fill(ink.accent.opacity(0.6)).frame(height: 1)
        }
        .padding(.vertical, 4)
        .accessibilityLabel("Now")
    }
}

private struct EventRow: View {
    let event: EventModel
    let ink: CoverPalette
    let now: Date

    @Environment(\.openURL) private var openURL
    @Default(.showFullEventTitles) private var fullTitles

    private var isPast: Bool { event.eventStatus(at: now) == .ended && Calendar.current.isDateInToday(event.start) }

    var body: some View {
        Button {
            if let url = event.calendarAppURL() { openURL(url) }
        } label: {
            if case .reminder(let done) = event.type { reminder(done: done) } else { meeting }
        }
        .buttonStyle(.plain)
        .padding(.vertical, 5)
        .overlay(alignment: .bottom) { Rectangle().fill(ink.surface).frame(height: 0.5) }
    }

    private var meeting: some View {
        HStack(alignment: .top, spacing: NitTheme.Space.s) {
            Capsule().fill(Color(event.calendar.color)).frame(width: 3)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.system(size: NitTheme.Size.body, weight: .medium))
                    .foregroundStyle(ink.primaryText)
                    .lineLimit(fullTitles ? nil : 2)
                if let location = event.location, !location.isEmpty {
                    Text(location)
                        .font(NitTheme.mono(NitTheme.Size.caption))
                        .foregroundStyle(ink.secondaryText)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if let call = MeetingLink.find(in: event), event.eventStatus(at: now) != .ended {
                Button {
                    NSWorkspace.shared.open(call.url)
                } label: {
                    Label("Join", systemImage: "video.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(ink.accent.opacity(0.2)))
                        .foregroundStyle(ink.accent)
                }
                .buttonStyle(.plain)
                .help("Join on \(call.service)")
            }
            times
        }
        .opacity(isPast ? 0.6 : 1)
    }

    private func reminder(done: Bool) -> some View {
        HStack(spacing: 8) {
            ReminderToggle(isOn: done, color: Color(event.calendar.color)) {
                Task { await CalendarManager.shared.setReminderCompleted(reminderID: event.id, completed: !done) }
            }
            Text(event.title)
                .font(.system(size: NitTheme.Size.body))
                .foregroundStyle(ink.primaryText)
                .strikethrough(done, color: ink.secondaryText)
                .lineLimit(fullTitles ? nil : 1)
            Spacer(minLength: 0)
            Group {
                if event.isAllDay { Text("All day") } else { Text(event.start, style: .time) }
            }
            .font(NitTheme.mono(NitTheme.Size.caption))
            .foregroundStyle(ink.secondaryText)
        }
        .opacity(done ? 0.4 : isPast ? 0.6 : 1)
    }

    private var times: some View {
        VStack(alignment: .trailing, spacing: 2) {
            if event.isAllDay {
                Text("All day").foregroundStyle(ink.primaryText)
            } else {
                Text(event.start, style: .time).foregroundStyle(ink.primaryText)
                Text(event.end, style: .time).foregroundStyle(ink.secondaryText)
            }
        }
        .font(NitTheme.mono(NitTheme.Size.caption))
        .lineLimit(1)
        .frame(minWidth: 44, alignment: .trailing)
    }
}

/// A round check for a reminder, in its list's colour.
struct ReminderToggle: View {
    let isOn: Bool
    let color: Color
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            ZStack {
                Circle().strokeBorder(color, lineWidth: 2)
                if isOn { Circle().fill(color).padding(3) }
            }
            .frame(width: 14, height: 14)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isOn ? "Mark as not done" : "Mark as done")
    }
}

#Preview {
    CalendarView()
        .frame(width: 215, height: 130)
        .background(.black)
        .environmentObject(NotchViewModel())
}
