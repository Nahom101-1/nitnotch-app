//
//  TrayActions.swift
//  NitNotch
//
//  What a click or a hover button does to a Tray item.
//

import AppKit
import UniformTypeIdentifiers

@MainActor
enum TrayActions {
    /// Files copied out keep their sandbox access until the next copy, so pasting works.
    private static var accessing: [URL] = []

    /// Puts the item on the clipboard: images as images (so they paste into chats), files as
    /// files, links as links, text as text.
    static func copy(_ item: ShelfItem) {
        let pasteboard = NSPasteboard.general
        // Find the file before touching the clipboard: a moved file must not wipe it
        var fileURL: URL?
        if case .file = item.kind {
            guard let url = ShelfStateViewModel.shared.resolveAndUpdateBookmark(for: item) else { return }
            fileURL = url
        }
        accessing.forEach { $0.stopAccessingSecurityScopedResource() }
        accessing = []
        pasteboard.clearContents()
        switch item.kind {
        case .text(let string):
            pasteboard.setString(string, forType: .string)
        case .link(let url):
            pasteboard.writeObjects([url as NSURL])
            pasteboard.setString(url.absoluteString, forType: .string)
        case .file:
            guard let url = fileURL else { return }
            if url.startAccessingSecurityScopedResource() { accessing = [url] }
            var objects: [NSPasteboardWriting] = [url as NSURL]
            // Pictures paste as pictures in chats; PDFs and documents stay files
            if let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image),
               !type.conforms(to: .pdf), let image = NSImage(contentsOf: url) {
                objects.insert(image, at: 0)
            }
            pasteboard.writeObjects(objects)
        }
        ClipboardWatcher.shared.noteOwnCopy()
        Metrics.shared.count(.clipsRecopied)
    }

    /// Copies a smart action's result (formatted JSON, a decoded string, a colour…).
    static func copyText(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        ClipboardWatcher.shared.noteOwnCopy()
        Metrics.shared.count(.clipsRecopied)
    }

    /// Each card's view, so the share menu can hang from the card that was shared.
    static let anchors = NSMapTable<NSString, NSView>.strongToWeakObjects()

    /// Opens the share menu under the first item's card (or at the pointer if it isn't showing).
    /// Text and links carry a title and preview, so the menu doesn't show a blank text icon.
    static func share(_ items: [ShelfItem]) {
        let payload: [Any] = items.compactMap { item in
            switch item.kind {
            case .text(let string):
                return NSPreviewRepresentingActivityItem(item: string, title: shareTitle(string),
                                                         image: nil, icon: NSImage(systemSymbolName: "text.quote", accessibilityDescription: nil))
            case .link(let url):
                return NSPreviewRepresentingActivityItem(item: url, title: url.host() ?? url.absoluteString,
                                                         image: nil, icon: NSImage(systemSymbolName: "link", accessibilityDescription: nil))
            case .file:
                return ShelfStateViewModel.shared.resolveAndUpdateBookmark(for: item)
            }
        }
        guard !payload.isEmpty else { return }
        let anchor = items.first.flatMap { anchors.object(forKey: $0.id.uuidString as NSString) }
        let provider = QuickShareProvider(id: "System Share Menu", imageData: nil, supportsRawText: true)
        Task { await QuickShareService.shared.shareFilesOrText(payload, using: provider, from: anchor) }
    }

    /// The first line of a text, short enough for the share menu's header.
    nonisolated static func shareTitle(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        guard !line.isEmpty else { return "Text" }
        return line.count > 60 ? String(line.prefix(59)) + "…" : line
    }
}
