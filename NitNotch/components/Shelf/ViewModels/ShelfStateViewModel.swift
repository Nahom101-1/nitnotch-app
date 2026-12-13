//
//  ShelfStateViewModel.swift
//  NitNotch
//
//  The Tray's items: adding (dropped, held, copied), removing, pinning, expiring, and
//  saving every change. The rules themselves (order, caps, expiry) live in TrayRules.
//

import AppKit
import Defaults

@MainActor
final class ShelfStateViewModel: ObservableObject {
    static let shared = ShelfStateViewModel()

    @Published private(set) var items: [ShelfItem] = [] {
        didSet {
            saveNow()
            scheduleExpiry()
        }
    }

    var isEmpty: Bool { items.isEmpty }

    /// Where each file item's bookmark points, so redraws don't go to the file system.
    private var resolved: [UUID: (bookmark: Data, url: URL)] = [:]
    private var expiryTask: Task<Void, Never>?
    private var clearAfterWatch: Any?

    private init() {
        items = ShelfPersistenceService.shared.load()
        // Files from copies that weren't kept, or from items removed while NitNotch quit
        let keep = Set(items.compactMap { item -> String? in
            guard item.isTemporary, case .file(let bookmark) = item.kind else { return nil }
            return Bookmark(data: bookmark).resolveURL()?.standardizedFileURL.path
        })
        Task.detached(priority: .background) { TemporaryFileStorageService.shared.sweep(keeping: keep) }
    }

    // MARK: - Adding

    /// Dropped on the notch: read, then added once each.
    func load(_ providers: [NSItemProvider]) {
        guard !providers.isEmpty else { return }
        Metrics.shared.count(.shelfDrops)
        Task { add(await TrayDrops.items(from: providers)) }
    }

    /// Adds what isn't already there, keeping the existing order.
    func add(_ newItems: [ShelfItem]) {
        var seen = Set(items.map(\.identityKey))
        let fresh = newItems.filter { seen.insert($0.identityKey).inserted }
        if !fresh.isEmpty { items += fresh }
    }

    /// A screenshot, download or copy, as the newest item; then trims to the caps.
    func hold(_ item: ShelfItem) {
        var next = TrayRules.inserting(item, into: items)
        let over = TrayRules.overCap(next)
        discard(next.filter { over.contains($0.id) })
        next.removeAll { over.contains($0.id) }
        items = next
    }

    // MARK: - Removing

    func remove(_ item: ShelfItem) {
        discard([item])
        items.removeAll { $0.id == item.id }
    }

    func removeAll() {
        discard(items)
        items = []
    }

    /// "Clear": everything except what's pinned.
    func clearUnpinned() { removeWhere { !$0.pinned } }

    /// Clipboard history switched off: the unpinned copies go.
    func forgetCopies() { removeWhere { $0.source == .copied && !$0.pinned } }

    /// Items whose files are gone (deleted in Finder, an ejected drive).
    func cleanupInvalidItems() {
        let files = items.compactMap { item -> (UUID, Data)? in
            if case .file(let bookmark) = item.kind { return (item.id, bookmark) }
            return nil
        }
        Task {
            var missing: Set<UUID> = []
            for (id, bookmark) in files where !(await Bookmark(data: bookmark).validate()) { missing.insert(id) }
            // Only those: anything added meanwhile stays
            if !missing.isEmpty { removeWhere { missing.contains($0.id) } }
        }
    }

    private func removeWhere(_ condition: (ShelfItem) -> Bool) {
        let gone = items.filter(condition)
        guard !gone.isEmpty else { return }
        discard(gone)
        let ids = Set(gone.map(\.id))
        items.removeAll { ids.contains($0.id) }
    }

    /// Deletes NitNotch's own files for these items and forgets their locations.
    private func discard(_ gone: [ShelfItem]) {
        for item in gone {
            item.cleanupStoredData()
            resolved[item.id] = nil
        }
    }

    // MARK: - Pinning, saving

    func setPinned(_ item: ShelfItem, _ pinned: Bool) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].pinned = pinned
    }

    /// Writes the Tray (also when "remember copies" changes what's kept on disk).
    func saveNow() {
        ShelfPersistenceService.shared.save(TrayRules.persisted(items, rememberCopies: Defaults[.trayRememberCopies]))
    }

    // MARK: - Expiry

    /// Begins clearing unpinned screenshots, downloads and copies when they're due.
    func startExpiry() {
        // A different "clear after" moves the next due time
        clearAfterWatch = Defaults.publisher(.trayClearAfter, options: []).sink { [weak self] _ in
            Task { @MainActor in
                self?.clearExpired()
                self?.scheduleExpiry()
            }
        }
        clearExpired()
        scheduleExpiry()
    }

    /// Sleeps until the next item is due, rather than checking every minute.
    private func scheduleExpiry() {
        expiryTask?.cancel()
        guard let due = TrayRules.nextExpiry(items, after: Defaults[.trayClearAfter].interval) else { return }
        expiryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(due.timeIntervalSinceNow, 0) + 1))
            guard !Task.isCancelled else { return }
            self?.clearExpired()
        }
    }

    func clearExpired(now: Date = Date()) {
        let gone = TrayRules.expired(items, now: now, after: Defaults[.trayClearAfter].interval)
        removeWhere { gone.contains($0.id) }
    }

    // MARK: - Files

    /// Where a file item is now. Cached; a moved file's bookmark is refreshed and saved.
    func resolveFileURL(for item: ShelfItem) -> URL? {
        guard case .file(let bookmark) = item.kind else { return nil }
        if let cached = resolved[item.id], cached.bookmark == bookmark { return cached.url }
        let (url, refreshed) = Bookmark(data: bookmark).resolve()
        guard let url else { return nil }
        resolved[item.id] = (refreshed ?? bookmark, url)
        if let refreshed {
            // Not during a view update: publishing then is not allowed
            Task { self.replaceBookmark(of: item.id, with: refreshed) }
        }
        return url
    }

    /// The same, for actions (copy, share, drag) that need the freshest answer.
    func resolveAndUpdateBookmark(for item: ShelfItem) -> URL? {
        resolved[item.id] = nil
        return resolveFileURL(for: item)
    }

    private func replaceBookmark(of id: UUID, with bookmark: Data) {
        guard let index = items.firstIndex(where: { $0.id == id }), case .file = items[index].kind else { return }
        items[index].kind = .file(bookmark: bookmark)
    }
}
