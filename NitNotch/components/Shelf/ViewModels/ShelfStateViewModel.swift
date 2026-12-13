//
//  ShelfStateViewModel.swift
//  NitNotch
//
//  Created by Alexander on 2025-10-09.

import AppKit
import Defaults
import Foundation

@MainActor
final class ShelfStateViewModel: ObservableObject {
    static let shared = ShelfStateViewModel()

    @Published private(set) var items: [ShelfItem] = [] {
        didSet {
            ShelfPersistenceService.shared.save(TrayRules.persisted(items, rememberCopies: Defaults[.trayRememberCopies]))
        }
    }

    @Published var isLoading: Bool = false

    var isEmpty: Bool { items.isEmpty }

    // Queue for deferred bookmark updates to avoid publishing during view updates
    private var pendingBookmarkUpdates: [ShelfItem.ID: Data] = [:]
    private var updateTask: Task<Void, Never>?

    private init() {
        items = ShelfPersistenceService.shared.load()
        // Files from copies that weren't kept, or items removed while NitNotch was quitting
        let keep = Set(items.compactMap { item -> String? in
            guard item.isTemporary, case .file(let bookmark) = item.kind else { return nil }
            return Bookmark(data: bookmark).resolveURL()?.standardizedFileURL.path
        })
        Task.detached(priority: .background) { TemporaryFileStorageService.shared.sweep(keeping: keep) }
    }


    func add(_ newItems: [ShelfItem]) {
        guard !newItems.isEmpty else { return }
        var merged = items
        // Deduplicate by identityKey while preserving order (existing first)
        var seen: Set<String> = Set(merged.map { $0.identityKey })
        for it in newItems {
            let key = it.identityKey
            if !seen.contains(key) {
                merged.append(it)
                seen.insert(key)
            }
        }
        items = merged
    }

    func remove(_ item: ShelfItem) {
        item.cleanupStoredData()
        items.removeAll { $0.id == item.id }
    }

    /// Empties the shelf in one change (one save, not one per item).
    func removeAll() {
        items.forEach { $0.cleanupStoredData() }
        items = []
    }

    // MARK: - Tray

    /// Clipboard history switched off: drop the unpinned copies it kept.
    func forgetCopies() {
        items.filter { $0.source == .copied && !$0.pinned }.forEach { $0.cleanupStoredData() }
        items.removeAll { $0.source == .copied && !$0.pinned }
    }

    /// Writes the Tray again, e.g. after "remember copies" changes what's kept on disk.
    func saveNow() {
        ShelfPersistenceService.shared.save(TrayRules.persisted(items, rememberCopies: Defaults[.trayRememberCopies]))
    }

    /// "Clear": everything except what's pinned.
    func clearUnpinned() {
        items.filter { !$0.pinned }.forEach { $0.cleanupStoredData() }
        items.removeAll { !$0.pinned }
    }

    /// Adds a screenshot or a copy as the newest item, then trims to the caps.
    func hold(_ item: ShelfItem) {
        var next = TrayRules.inserting(item, into: items)
        let over = TrayRules.overCap(next)
        next.filter { over.contains($0.id) }.forEach { $0.cleanupStoredData() }
        next.removeAll { over.contains($0.id) }
        items = next
    }

    func setPinned(_ item: ShelfItem, _ pinned: Bool) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].pinned = pinned
    }

    /// Clears unpinned screenshots and copies past their time.
    func clearExpired(now: Date = Date()) {
        let gone = TrayRules.expired(items, now: now, after: Defaults[.trayClearAfter].interval)
        guard !gone.isEmpty else { return }
        items.filter { gone.contains($0.id) }.forEach { $0.cleanupStoredData() }
        items.removeAll { gone.contains($0.id) }
    }

    private var expiryTask: Task<Void, Never>?

    /// Checks for expired items every minute while NitNotch runs.
    func startExpiry() {
        expiryTask?.cancel()
        expiryTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.clearExpired()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    func updateBookmark(for item: ShelfItem, bookmark: Data) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        if case .file = items[idx].kind {
            items[idx].kind = .file(bookmark: bookmark)
        }
    }

    private func scheduleDeferredBookmarkUpdate(for item: ShelfItem, bookmark: Data) {
        pendingBookmarkUpdates[item.id] = bookmark
        
        // Cancel existing task and schedule a new one
        updateTask?.cancel()
        updateTask = Task { @MainActor [weak self] in
            await Task.yield()
            
            guard let self = self else { return }
            
            for (itemID, bookmarkData) in self.pendingBookmarkUpdates {
                if let idx = self.items.firstIndex(where: { $0.id == itemID }),
                   case .file = self.items[idx].kind {
                    self.items[idx].kind = .file(bookmark: bookmarkData)
                }
            }
            
            self.pendingBookmarkUpdates.removeAll()
        }
    }


    func load(_ providers: [NSItemProvider]) {
        guard !providers.isEmpty else { return }
        isLoading = true
        Metrics.shared.count(.shelfDrops)
        Task { [weak self] in
            let dropped = await TrayDrops.items(from: providers)
            await MainActor.run {
                self?.add(dropped)
                self?.isLoading = false
            }
        }
    }

    func cleanupInvalidItems() {
        Task { [weak self] in
            guard let self else { return }
            var invalid: Set<UUID> = []
            for item in self.items {
                if case .file(let data) = item.kind, !(await Bookmark(data: data).validate()) {
                    item.cleanupStoredData()
                    invalid.insert(item.id)
                }
            }
            // Remove only what failed: items added while this ran must survive
            guard !invalid.isEmpty else { return }
            await MainActor.run { self.items.removeAll { invalid.contains($0.id) } }
        }
    }


    func resolveFileURL(for item: ShelfItem) -> URL? {
        guard case .file(let bookmarkData) = item.kind else { return nil }
        let bookmark = Bookmark(data: bookmarkData)
        let result = bookmark.resolve()
        if let refreshed = result.refreshedData, refreshed != bookmarkData {
            NSLog("Bookmark for \(item) stale; refreshing")
            scheduleDeferredBookmarkUpdate(for: item, bookmark: refreshed)
        }
        return result.url
    }

    func resolveAndUpdateBookmark(for item: ShelfItem) -> URL? {
        guard case .file(let bookmarkData) = item.kind else { return nil }
        let bookmark = Bookmark(data: bookmarkData)
        let result = bookmark.resolve()
        if let refreshed = result.refreshedData, refreshed != bookmarkData {
            NSLog("Bookmark for \(item) stale; refreshing")
            updateBookmark(for: item, bookmark: refreshed)
        }
        return result.url
    }

}
