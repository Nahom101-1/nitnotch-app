//
//  TrayItemView.swift
//  NitNotch
//
//  One card in the Tray, interactive: click copies it, ⌘/⇧-click selects, dragging takes
//  it (or the selection) to any app, right-click opens the menu, and hovering shows pin,
//  share, remove and the wand of smart copies and quick actions.
//

import AppKit
import Defaults
import SwiftUI

struct TrayItemView: View {
    let item: ShelfItem
    /// The cards in display order, for ⇧-click ranges.
    let order: [UUID]

    @ObservedObject private var selection = TraySelection.shared
    @State private var thumbnail: NSImage?
    @State private var isHovering = false
    @State private var notice: String?
    @State private var noticeTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            TrayCard(item: item, thumbnail: thumbnail, isSelected: selection.isSelected(item.id),
                     isHovering: isHovering, notice: notice)
                .offset(y: selection.isDragging && selection.isSelected(item.id) ? -4 : 0)
            TrayItemSource(item: item, thumbnail: thumbnail, onClick: click, onCopy: copy)
            if isHovering && !selection.isDragging {
                hoverButtons.transition(.opacity)
            }
        }
        .frame(width: TrayCard.side, height: TrayCard.side + 30)
        .onHover { isHovering = $0 }
        .animation(NitMotion.quick, value: isHovering)
        .animation(NitMotion.quick, value: selection.isDragging)
        .task(id: item.id) { thumbnail = await TrayThumbnails.thumbnail(for: item, side: TrayCard.side) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Copy") { copy() }
    }

    // MARK: - Clicks

    private func click(_ event: NSEvent) {
        let flags = event.modifierFlags
        if flags.contains(.command) {
            selection.toggle(item.id)
        } else if flags.contains(.shift) {
            selection.extend(to: item.id, in: order)
        } else {
            selection.select(item.id)
            if event.clickCount == 2 { TrayQuickLook.shared.show([item]) }
        }
    }

    private func copy() {
        TrayActions.copy(item)
        flash("Copied")
    }

    private func flash(_ text: String) {
        noticeTask?.cancel()
        notice = text
        guard text != "Working…" else { return }
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            notice = nil
        }
    }

    // MARK: - Hover buttons

    /// Two small controls in the corners, so the preview stays readable: remove, and one
    /// menu with everything else (the same as right-clicking).
    private var hoverButtons: some View {
        VStack {
            HStack {
                Spacer()
                cornerButton("xmark", "Remove") { ShelfStateViewModel.shared.remove(item) }
            }
            Spacer()
            HStack {
                Spacer()
                moreMenu
            }
        }
        .padding(5)
        .frame(width: TrayCard.side, height: TrayCard.side)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func cornerButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { cornerIcon(symbol) }
            .buttonStyle(PressScaleButtonStyle())
            .help(label)
            .accessibilityLabel(label)
    }

    private func cornerIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 8, weight: .bold))
            .foregroundStyle(.white.opacity(0.9))
            .frame(width: 18, height: 18)
            .background(Circle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark))
            .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
    }

    /// Pin, share, smart copies for text and quick actions for images and links.
    private var moreMenu: some View {
        let smart: [SmartText.Action] = {
            if case .text(let string) = item.kind { return SmartText.actions(for: string) }
            return []
        }()
        let quick = TrayQuickAction.available(for: item)
        return Menu {
            Button(item.pinned ? "Unpin" : "Pin") { ShelfStateViewModel.shared.setPinned(item, !item.pinned) }
            Button("Share…") { TrayActions.share([item]) }
            if !smart.isEmpty || !quick.isEmpty { Divider() }
            ForEach(smart) { action in
                Button(action.title) {
                    TrayActions.copyText(action.result)
                    flash("Copied")
                }
            }
            ForEach(quick) { action in
                Button(action.title) {
                    flash("Working…")
                    Task { flash(await action.run(on: item)) }
                }
            }
        } label: {
            cornerIcon("ellipsis")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("More")
        .accessibilityLabel("More")
    }
}

/// The AppKit layer under a card: clicks, right-clicks and drags (SwiftUI's onDrag can't
/// drag several items or tell a click from the start of a drag well enough).
private struct TrayItemSource: NSViewRepresentable {
    let item: ShelfItem
    let thumbnail: NSImage?
    let onClick: (NSEvent) -> Void
    let onCopy: () -> Void

    func makeNSView(context: Context) -> SourceView { SourceView() }

    func updateNSView(_ view: SourceView, context: Context) {
        view.item = item
        view.thumbnail = thumbnail
        view.onClick = onClick
        view.onCopy = onCopy
        TrayActions.anchors.setObject(view, forKey: item.id.uuidString as NSString)
    }

    final class SourceView: NSView, NSDraggingSource {
        var item: ShelfItem?
        var thumbnail: NSImage?
        var onClick: ((NSEvent) -> Void)?
        var onCopy: (() -> Void)?

        private var mouseDown: NSEvent?
        private var dragged: [ShelfItem] = []
        private var accessing: [URL] = []

        override func mouseDown(with event: NSEvent) {
            mouseDown = event
            onClick?(event)
        }

        override func mouseUp(with event: NSEvent) {
            // Still set means no drag started; modifiers mean selecting, not copying
            if let down = mouseDown, down.clickCount == 1,
               down.modifierFlags.intersection([.shift, .command, .control, .option]).isEmpty {
                onCopy?()
            }
            mouseDown = nil
        }

        override func rightMouseDown(with event: NSEvent) {
            guard let item else { return }
            let targets = MainActor.assumeIsolated {
                if !TraySelection.shared.isSelected(item.id) { TraySelection.shared.select(item.id) }
                return TraySelection.shared.targets(for: item, in: ShelfStateViewModel.shared.items)
            }
            NSMenu.popUpContextMenu(MainActor.assumeIsolated { TrayMenu.build(for: targets) }, with: event, for: self)
        }

        override func mouseDragged(with event: NSEvent) {
            guard let down = mouseDown, let item else { return }
            let distance = hypot(event.locationInWindow.x - down.locationInWindow.x,
                                 event.locationInWindow.y - down.locationInWindow.y)
            guard distance > 3 else { return }
            mouseDown = nil
            let targets = MainActor.assumeIsolated {
                TraySelection.shared.targets(for: item, in: ShelfStateViewModel.shared.items)
            }
            let draggingItems = targets.compactMap { target -> NSDraggingItem? in
                guard let writer = pasteboardItem(for: target) else { return nil }
                let dragging = NSDraggingItem(pasteboardWriter: writer)
                let image = (target.id == item.id ? thumbnail : nil) ?? target.icon
                dragging.setDraggingFrame(NSRect(x: 0, y: 0, width: 64, height: 64), contents: image)
                return dragging
            }
            guard !draggingItems.isEmpty else { return }
            dragged = targets
            beginDraggingSession(with: draggingItems, event: event, source: self)
        }

        private func pasteboardItem(for item: ShelfItem) -> NSPasteboardItem? {
            let entry = NSPasteboardItem()
            switch item.kind {
            case .file:
                guard let url = MainActor.assumeIsolated({ ShelfStateViewModel.shared.resolveAndUpdateBookmark(for: item) })
                else { return nil }
                // Keep access open until the drop lands
                if url.startAccessingSecurityScopedResource() { accessing.append(url) }
                entry.setString(url.absoluteString, forType: .fileURL)
                entry.setString(url.path, forType: .string)
            case .text(let string):
                entry.setString(string, forType: .string)
            case .link(let url):
                entry.setString(url.absoluteString, forType: .URL)
                entry.setString(url.absoluteString, forType: .string)
            }
            return entry
        }

        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            Defaults[.copyOnDrag] ? .copy : (context == .outsideApplication ? [.copy, .move] : [.copy, .move, .generic])
        }

        func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
            MainActor.assumeIsolated { TraySelection.shared.beginDrag() }
        }

        func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
            accessing.forEach { $0.stopAccessingSecurityScopedResource() }
            accessing = []
            let removed = dragged
            dragged = []
            MainActor.assumeIsolated {
                TraySelection.shared.endDrag()
                if Defaults[.autoRemoveShelfItems] && !operation.isEmpty {
                    removed.forEach { ShelfStateViewModel.shared.remove($0) }
                }
            }
        }
    }
}
