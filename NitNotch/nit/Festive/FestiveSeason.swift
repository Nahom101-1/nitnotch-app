//
//  FestiveSeason.swift
//  NitNotch
//
//  The Christmas theme: snow, lights and a sleigh in the notch from 1 December to
//  6 January. On by default; outside the season it never shows, so it needs no update to
//  go away. On Christmas Eve and Day the notch wishes a merry Christmas, once a day.
//

import Defaults
import Foundation
import SwiftUI

extension Defaults.Keys {
    /// Snow, lights and a sleigh in the notch during the Christmas season.
    static let christmasTheme = Key<Bool>("christmasTheme", default: true)
    /// The day the sleigh last flew, so it crosses once a day.
    static let lastSleighDay = Key<String>("lastSleighDay", default: "")
    /// The day NitNotch last wished a merry Christmas.
    static let lastChristmasGreeting = Key<String>("lastChristmasGreeting", default: "")
}

enum FestiveSeason {
    /// 1 December through 6 January.
    static func isActive(on date: Date, calendar: Calendar = .current) -> Bool {
        let parts = calendar.dateComponents([.month, .day], from: date)
        guard let month = parts.month, let day = parts.day else { return false }
        return month == 12 || (month == 1 && day <= 6)
    }

    /// The theme is on and it's the season.
    static func showsNow(enabled: Bool = Defaults[.christmasTheme], date: Date = .now) -> Bool {
        enabled && isActive(on: date)
    }

    /// Christmas Eve or Christmas Day.
    static func isChristmas(_ date: Date, calendar: Calendar = .current) -> Bool {
        let parts = calendar.dateComponents([.month, .day], from: date)
        return parts.month == 12 && (parts.day == 24 || parts.day == 25)
    }

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }

    /// True the first time it's asked on a given day, which it then remembers.
    static func claimDay(_ key: Defaults.Key<String>, date: Date = .now, calendar: Calendar = .current) -> Bool {
        let today = dayKey(date, calendar: calendar)
        guard Defaults[key] != today else { return false }
        Defaults[key] = today
        return true
    }
}

extension FestiveSeason {
    /// What the notch says about the season on a given day, for the hover peek and the
    /// Christmas greeting.
    struct Greeting: Equatable {
        let title: String
        let detail: String
    }

    static func greeting(on date: Date, calendar: Calendar = .current) -> Greeting {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 0, month = parts.month ?? 12, day = parts.day ?? 1
        if month == 12 && day == 24 {
            return Greeting(title: "Christmas Eve", detail: "Santa’s on his way")
        }
        if month == 12 && day == 25 {
            return Greeting(title: "Merry Christmas", detail: "from NitNotch")
        }
        if month == 12 {
            return Greeting(title: "Happy holidays", detail: "from NitNotch")
        }
        return Greeting(title: "Happy New Year", detail: "\(year)")
    }
}

/// Asks the open notch for the sleigh and the closed notch for confetti.
@MainActor
final class FestiveCenter: ObservableObject {
    static let shared = FestiveCenter()

    struct SleighRequest: Equatable {
        let id = UUID()
        /// Open the notch for it (from Settings, where the notch is closed).
        let opens: Bool
    }

    @Published private(set) var sleigh: SleighRequest?
    @Published private(set) var confetti: Date?
    /// A sleigh asked for while the notch was closed flies when it next opens.
    var sleighPending = false

    func sendSleigh(opening: Bool = false) {
        sleighPending = true
        sleigh = SleighRequest(opens: opening)
    }

    func celebrate() { confetti = .now }
}

/// Where the pointer is over the open notch, read by the snow each frame.
@MainActor
final class SnowPointer {
    static let shared = SnowPointer()
    var location: CGPoint?
}

/// Wishes a merry Christmas on the 24th and 25th, the first time NitNotch runs that day.
@MainActor
final class FestiveGreeter {
    static let shared = FestiveGreeter()
    private var timer: Timer?

    func start() {
        greetIfDue()
        timer?.invalidate()
        // A Mac left on overnight still hears it on the day
        timer = Timer.scheduledTimer(withTimeInterval: 30 * 60, repeats: true) { _ in
            MainActor.assumeIsolated { FestiveGreeter.shared.greetIfDue() }
        }
    }

    func greetIfDue(now: Date = .now) {
        guard Defaults[.christmasTheme], FestiveSeason.isChristmas(now),
              FestiveSeason.claimDay(.lastChristmasGreeting, date: now) else { return }
        present(now: now)
    }

    /// The present: a gift that opens in the closed notch, confetti, and the greeting.
    func present(now: Date = .now) {
        let greeting = FestiveSeason.isChristmas(now) ? FestiveSeason.greeting(on: now)
            : FestiveSeason.Greeting(title: "Merry Christmas", detail: "from NitNotch")
        PingCenter.shared.post(title: greeting.title, detail: greeting.detail, status: .info, prominent: true,
                               duration: 12, tag: "festive-\(FestiveSeason.dayKey(now))", badge: "🎁")
        FestiveCenter.shared.celebrate()
    }
}
