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
        PingCenter.shared.post(title: "Merry Christmas", detail: "from NitNotch", status: .info, prominent: true,
                               duration: 12, tag: "festive-\(FestiveSeason.dayKey(now))", badge: "🎄")
    }
}
