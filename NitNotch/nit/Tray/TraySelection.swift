//
//  TraySelection.swift
//  NitNotch
//
//  Which Tray cards are selected (⌘-click adds, ⇧-click extends) and whether a drag is
//  under way. Selection only matters for dragging or acting on several cards at once;
//  a plain click copies a card and selects just that one.
//

import Combine
import Foundation

@MainActor
final class TraySelection: ObservableObject {
    static let shared = TraySelection()

    @Published private(set) var ids: Set<UUID> = []
    @Published private(set) var isDragging = false
    private var anchor: UUID?

    private init() {}

    func isSelected(_ id: UUID) -> Bool { ids.contains(id) }

    func select(_ id: UUID) {
        ids = [id]
        anchor = id
    }

    func toggle(_ id: UUID) {
        if ids.contains(id) { ids.remove(id) } else { ids.insert(id) }
        anchor = id
    }

    /// Selects everything between the last clicked card and this one, in display order.
    func extend(to id: UUID, in ordered: [UUID]) {
        guard let anchor, let from = ordered.firstIndex(of: anchor), let to = ordered.firstIndex(of: id) else {
            select(id)
            return
        }
        ids = Set(ordered[min(from, to)...max(from, to)])
    }

    func clear() {
        ids = []
        anchor = nil
    }

    /// The items an action applies to: the selection if this item is part of it, else just it.
    func targets(for item: ShelfItem, in items: [ShelfItem]) -> [ShelfItem] {
        ids.contains(item.id) && ids.count > 1 ? items.filter { ids.contains($0.id) } : [item]
    }

    func beginDrag() { isDragging = true }
    func endDrag() { isDragging = false }
}
