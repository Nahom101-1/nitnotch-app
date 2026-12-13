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

    /// Opens the share menu for the items at the pointer.
    static func share(_ items: [ShelfItem]) {
        let payload: [Any] = items.compactMap { item in
            switch item.kind {
            case .text(let string): return string
            case .link(let url): return url
            case .file: return ShelfStateViewModel.shared.resolveAndUpdateBookmark(for: item)
            }
        }
        guard !payload.isEmpty else { return }
        let provider = QuickShareProvider(id: "System Share Menu", imageData: nil, supportsRawText: true)
        Task { await QuickShareService.shared.shareFilesOrText(payload, using: provider, from: nil) }
    }
}
