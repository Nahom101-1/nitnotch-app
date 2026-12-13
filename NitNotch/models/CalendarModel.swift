//
//  CalendarModel.swift
//  NitNotch
//
//  A calendar or reminder list, as settings list them and events carry them.
//

import AppKit

struct CalendarModel: Equatable {
    let id: String
    /// The account it belongs to ("iCloud", "Google"), or "Other" for local ones.
    let account: String
    let title: String
    let color: NSColor
    let isSubscribed: Bool
    /// A reminder list rather than an event calendar.
    let isReminder: Bool
}
