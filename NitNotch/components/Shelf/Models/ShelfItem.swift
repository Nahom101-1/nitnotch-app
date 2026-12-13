//
//  ShelfItem.swift
//  NitNotch
//
//  One thing in the Tray: a file (kept as a security-scoped bookmark), some text or a
//  link, where it came from, when, and whether it's pinned. Saved to disk as JSON; the
//  format below must keep reading what earlier versions wrote.
//

import AppKit

enum ShelfItemKind: Codable, Equatable, Sendable {
    case file(bookmark: Data)
    case text(string: String)
    case link(url: URL)

    // Saved as {"type": "file" | "text" | "link", "value": …}
    private enum Key: String, CodingKey { case type, value }
    private enum Tag: String, Codable { case file, text, link }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        switch try c.decode(Tag.self, forKey: .type) {
        case .file: self = .file(bookmark: try c.decode(Data.self, forKey: .value))
        case .text: self = .text(string: try c.decode(String.self, forKey: .value))
        case .link: self = .link(url: try c.decode(URL.self, forKey: .value))
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        switch self {
        case .file(let bookmark):
            try c.encode(Tag.file, forKey: .type)
            try c.encode(bookmark, forKey: .value)
        case .text(let string):
            try c.encode(Tag.text, forKey: .type)
            try c.encode(string, forKey: .value)
        case .link(let url):
            try c.encode(Tag.link, forKey: .type)
            try c.encode(url, forKey: .value)
        }
    }
}

/// How an item got into the Tray; decides how long it stays and which filter shows it.
enum TraySource: String, Codable, Sendable {
    /// Dropped on the notch: kept until removed.
    case dropped
    /// A new screenshot, held automatically.
    case screenshot
    /// Something copied, kept in memory unless the user asks to remember copies.
    case copied
    /// A finished download, held automatically.
    case downloaded
}

@MainActor
struct ShelfItem: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var kind: ShelfItemKind
    /// The file belongs to NitNotch (a copied image, a selfie) and goes when the item does.
    var isTemporary: Bool
    var source: TraySource
    var addedAt: Date
    /// Pinned items are never cleared automatically.
    var pinned: Bool

    init(id: UUID = UUID(), kind: ShelfItemKind, isTemporary: Bool = false,
         source: TraySource = .dropped, addedAt: Date = Date(), pinned: Bool = false) {
        self.id = id
        self.kind = kind
        self.isTemporary = isTemporary
        self.source = source
        self.addedAt = addedAt
        self.pinned = pinned
    }

    private enum CodingKeys: String, CodingKey { case id, kind, isTemporary, source, addedAt, pinned }

    // Items saved by older versions have no source, date or pin: they were dropped, just now
    nonisolated init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        kind = try c.decode(ShelfItemKind.self, forKey: .kind)
        isTemporary = try c.decodeIfPresent(Bool.self, forKey: .isTemporary) ?? false
        source = try c.decodeIfPresent(TraySource.self, forKey: .source) ?? .dropped
        addedAt = try c.decodeIfPresent(Date.self, forKey: .addedAt) ?? Date()
        pinned = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
    }

    /// The file, wherever it has moved to since.
    var fileURL: URL? {
        guard case .file = kind else { return nil }
        return ShelfStateViewModel.shared.resolveFileURL(for: self)
    }

    /// What the card is called: the file's name, the text, or the link without its scheme.
    var displayName: String {
        switch kind {
        case .file:
            guard let url = fileURL else { return "" }
            return (try? url.resourceValues(forKeys: [.localizedNameKey]).localizedName) ?? url.lastPathComponent
        case .text(let string):
            return string.trimmingCharacters(in: .whitespacesAndNewlines)
        case .link(let url):
            let s = url.absoluteString
            for scheme in ["https://", "http://"] where s.hasPrefix(scheme) { return String(s.dropFirst(scheme.count)) }
            return s
        }
    }

    var icon: NSImage {
        switch kind {
        case .file:
            return fileURL.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSImage()
        case .text:
            return NSImage(systemSymbolName: "text.justifyleft", accessibilityDescription: nil) ?? NSImage()
        case .link:
            return NSImage(systemSymbolName: "link", accessibilityDescription: nil) ?? NSImage()
        }
    }

    /// Two items with the same key are the same thing (the Tray keeps one).
    var identityKey: String {
        switch kind {
        case .file(let bookmark):
            if let url = Bookmark(data: bookmark).resolveURL() { return "file://" + url.standardizedFileURL.path }
            return "file://missing/" + bookmark.base64EncodedString()
        case .link(let url): return "link://" + url.absoluteString
        case .text(let string): return "text://" + string
        }
    }

    /// Deletes NitNotch's own file for this item, if it has one.
    func cleanupStoredData() {
        guard isTemporary, case .file(let bookmark) = kind, let url = Bookmark(data: bookmark).resolveURL() else { return }
        TemporaryFileStorageService.shared.removeTemporaryFileIfNeeded(at: url)
    }
}
