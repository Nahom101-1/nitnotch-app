//
//  TrayRules.swift
//  NitNotch
//
//  What the Tray keeps and for how long, as plain functions over the item list so they
//  can be tested: duplicates move to the front, screenshots and copies expire unless
//  pinned, and each of those is capped. Dropped files stay until the user removes them.
//

import Defaults
import Foundation

enum TrayFilter: String, CaseIterable, Identifiable {
    case all, screenshots, downloads, copied, files

    var id: Self { self }

    var title: String {
        switch self {
        case .all: "All"
        case .screenshots: "Screenshots"
        case .downloads: "Downloads"
        case .copied: "Copied"
        case .files: "Files"
        }
    }

    @MainActor
    func matches(_ item: ShelfItem) -> Bool {
        switch self {
        case .all: true
        case .screenshots: item.source == .screenshot
        case .downloads: item.source == .downloaded
        case .copied: item.source == .copied
        case .files: item.source == .dropped
        }
    }
}

/// How long unpinned screenshots and copies stay.
enum TrayClearAfter: String, CaseIterable, Identifiable, Defaults.Serializable {
    case hour, day, week, never

    var id: Self { self }

    var title: String {
        switch self {
        case .hour: "After an hour"
        case .day: "After a day"
        case .week: "After a week"
        case .never: "Never"
        }
    }

    var interval: TimeInterval? {
        switch self {
        case .hour: 3600
        case .day: 86_400
        case .week: 7 * 86_400
        case .never: nil
        }
    }
}

extension Defaults.Keys {
    /// Hold new screenshots in the Tray.
    static let trayScreenshots = Key<Bool>("trayScreenshots", default: true)
    /// Keep a history of what's copied.
    static let trayClipboard = Key<Bool>("trayClipboard", default: true)
    /// Keep copied items after NitNotch quits (off: they live in memory only).
    static let trayRememberCopies = Key<Bool>("trayRememberCopies", default: false)
    static let trayClearAfter = Key<TrayClearAfter>("trayClearAfter", default: .day)
    /// Apps whose copies never enter the Tray, by bundle ID.
    static let trayExcludedApps = Key<[String]>("trayExcludedApps", default: [
        "com.1password.1password", "com.agilebits.onepassword7", "com.bitwarden.desktop",
        "com.apple.keychainaccess", "com.apple.Passwords", "com.lastpass.LastPass", "com.dashlane.dashlanephonefinal",
    ])
    /// Security-scoped access to the screenshots folder, granted once by the user.
    static let screenshotsFolderBookmark = Key<Data?>("screenshotsFolderBookmark", default: nil)
}

@MainActor
enum TrayRules {
    /// Screenshots and copies each keep at most this many unpinned items.
    nonisolated static let cap = 50

    /// `item` added as the newest; an older copy of the same thing is replaced, keeping its pin.
    static func inserting(_ item: ShelfItem, into items: [ShelfItem]) -> [ShelfItem] {
        var next = item
        var rest = items
        if let index = rest.firstIndex(where: { $0.identityKey == item.identityKey }) {
            next.pinned = next.pinned || rest[index].pinned
            // A file you dropped stays a dropped file when you copy it again later
            if strength(rest[index].source) > strength(next.source) { next.source = rest[index].source }
            rest.remove(at: index)
        }
        return rest + [next]
    }

    /// Dropped items are kept on purpose; held ones are kept automatically; copies are fleeting.
    private static func strength(_ source: TraySource) -> Int {
        switch source {
        case .dropped: 2
        case .screenshot, .downloaded: 1
        case .copied: 0
        }
    }

    /// Unpinned screenshots and copies older than `after`. Dropped files never expire.
    static func expired(_ items: [ShelfItem], now: Date, after: TimeInterval?) -> Set<UUID> {
        guard let after else { return [] }
        return Set(items.filter { !$0.pinned && $0.source != .dropped && now.timeIntervalSince($0.addedAt) > after }
            .map(\.id))
    }

    /// When the next item expires, if any will: the expiry timer sleeps until then.
    static func nextExpiry(_ items: [ShelfItem], after: TimeInterval?) -> Date? {
        guard let after else { return nil }
        return items.filter { !$0.pinned && $0.source != .dropped }.map { $0.addedAt.addingTimeInterval(after) }.min()
    }

    /// The oldest unpinned screenshots and copies beyond the cap.
    static func overCap(_ items: [ShelfItem], cap: Int = cap) -> Set<UUID> {
        var drop: Set<UUID> = []
        for source in [TraySource.screenshot, .downloaded, .copied] {
            let unpinned = items.filter { $0.source == source && !$0.pinned }.sorted { $0.addedAt < $1.addedAt }
            drop.formUnion(unpinned.dropLast(cap).map(\.id))
        }
        return drop
    }

    /// What goes to disk: copies only when the user asked to remember them (or pinned them).
    static func persisted(_ items: [ShelfItem], rememberCopies: Bool) -> [ShelfItem] {
        rememberCopies ? items : items.filter { $0.source != .copied || $0.pinned }
    }

    /// Pinned first, then newest first, matching the search if there is one.
    static func ordered(_ items: [ShelfItem], filter: TrayFilter, search: String = "") -> [ShelfItem] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return items.filter(filter.matches)
            .filter { query.isEmpty || matches($0, query) }
            .sorted { $0.pinned != $1.pinned ? $0.pinned : $0.addedAt > $1.addedAt }
    }

    /// Searches the text of copies and links and the names of files.
    static func matches(_ item: ShelfItem, _ query: String) -> Bool {
        let haystack: String
        switch item.kind {
        case .text(let string): haystack = string
        case .link(let url): haystack = url.absoluteString
        case .file: haystack = item.displayName
        }
        return haystack.localizedStandardContains(query)
    }
}
