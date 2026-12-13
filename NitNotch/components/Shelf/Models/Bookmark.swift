//
//  Bookmark.swift
//  NitNotch
//
//  A file in the Tray is kept as a security-scoped bookmark: it survives the file being
//  moved or renamed, and lets the sandboxed app open it again after a restart.
//

import Foundation

struct Bookmark: Sendable, Equatable, Codable {
    let data: Data

    init(data: Data) {
        self.data = data
    }

    /// Fails for anything but an existing file.
    init(url: URL) throws {
        guard url.isFileURL, FileManager.default.fileExists(atPath: url.path) else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: url.path])
        }
        data = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    /// Where the file is now, and fresh bookmark data when the old data has gone stale
    /// (the file moved): save that, or the next lookup costs more.
    func resolve() -> (url: URL?, refreshedData: Data?) {
        guard !data.isEmpty else { return (nil, nil) }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil,
                                 bookmarkDataIsStale: &stale) else { return (nil, nil) }
        return (url, stale ? try? url.bookmarkData(options: .withSecurityScope) : nil)
    }

    func resolveURL() -> URL? { resolve().url }

    /// Whether the file is still there.
    func validate() async -> Bool {
        guard let url = resolveURL() else { return false }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        return FileManager.default.fileExists(atPath: url.path)
    }
}
