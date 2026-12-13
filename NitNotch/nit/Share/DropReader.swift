//
//  DropReader.swift
//  NitNotch
//
//  What was dropped on the notch: a file, a web link, text, or raw data (an image dragged
//  out of a browser, say). Each drag item is read once, in that order of preference.
//

import AppKit
import UniformTypeIdentifiers

enum Dropped: Equatable {
    case file(URL)
    case link(URL)
    case text(String)
    case data(Data, name: String?)
}

enum DropReader {
    static func read(_ providers: [NSItemProvider]) async -> [Dropped] {
        var dropped: [Dropped] = []
        for provider in providers {
            if let item = await read(provider) { dropped.append(item) }
        }
        return dropped
    }

    static func read(_ provider: NSItemProvider) async -> Dropped? {
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier),
           let url = await url(from: provider, type: .fileURL), url.isFileURL {
            return .file(url)
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
           let url = await url(from: provider, type: .url), url.scheme != nil {
            return url.isFileURL ? .file(url) : .link(url)
        }
        for type in [UTType.utf8PlainText, .plainText] where provider.hasItemConformingToTypeIdentifier(type.identifier) {
            if let text = await item(from: provider, type: type).flatMap(Self.text(from:)), !text.isEmpty {
                return .text(text)
            }
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.data.identifier),
           let data = await dataRepresentation(from: provider) {
            return .data(data, name: provider.suggestedName)
        }
        if let url = await url(from: provider, type: .item), url.isFileURL {
            return .file(url)
        }
        return nil
    }

    // MARK: - Decoding what providers hand back

    /// A URL from whatever form a provider used: a URL, a URL or path string, or bookmark data.
    static func url(fromItem item: Any?) -> URL? {
        switch item {
        case let url as URL:
            return url
        case let string as String:
            return url(fromString: string)
        case let data as Data:
            if let string = String(data: data, encoding: .utf8), let url = url(fromString: string) { return url }
            var stale = false
            return try? URL(resolvingBookmarkData: data, options: [.withSecurityScope, .withoutUI], bookmarkDataIsStale: &stale)
        default:
            return nil
        }
    }

    private static func url(fromString string: String) -> URL? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        if trimmed.hasPrefix("/") { return URL(fileURLWithPath: trimmed) }
        guard let url = URL(string: trimmed), url.scheme != nil else { return nil }
        return url
    }

    static func text(from item: Any) -> String? {
        switch item {
        case let string as String: string
        case let attributed as NSAttributedString: attributed.string
        case let data as Data: String(data: data, encoding: .utf8)
        default: nil
        }
    }

    // MARK: - Loading

    private static func item(from provider: NSItemProvider, type: UTType) async -> Any? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: type.identifier, options: nil) { item, _ in
                continuation.resume(returning: item)
            }
        }
    }

    private static func url(from provider: NSItemProvider, type: UTType) async -> URL? {
        url(fromItem: await item(from: provider, type: type))
    }

    private static func dataRepresentation(from provider: NSItemProvider) async -> Data? {
        await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.data.identifier) { data, _ in
                continuation.resume(returning: data)
            }
        }
    }
}

/// Dropped things as Tray items.
enum TrayDrops {
    @MainActor
    static func items(from providers: [NSItemProvider]) async -> [ShelfItem] {
        var items: [ShelfItem] = []
        for dropped in await DropReader.read(providers) {
            switch dropped {
            case .file(let url):
                if let bookmark = try? Bookmark(url: url) {
                    items.append(ShelfItem(kind: .file(bookmark: bookmark.data), isTemporary: false))
                }
            case .link(let url):
                items.append(ShelfItem(kind: .link(url: url), isTemporary: false))
            case .text(let text):
                items.append(ShelfItem(kind: .text(string: text), isTemporary: false))
            case .data(let data, let name):
                if let file = await TemporaryFileStorageService.shared.createTempFile(for: .data(data, suggestedName: name)),
                   let bookmark = try? Bookmark(url: file) {
                    items.append(ShelfItem(kind: .file(bookmark: bookmark.data), isTemporary: true))
                }
            }
        }
        return items
    }
}
