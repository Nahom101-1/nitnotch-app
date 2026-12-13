//
//  TemporaryFileStorageService.swift
//  NitNotch
//
//  Files NitNotch makes for the Tray (a copied image, a lyric selfie, dropped data, text
//  saved for a service that only takes files). They live in Application Support, not the
//  system temp folder, which macOS empties on its own, so a pinned item keeps its file.
//  Each file gets its own folder, so its name can be anything without clashing.
//

import Foundation

enum TempFileType {
    case data(Data, suggestedName: String?)
    case text(String)
}

final class TemporaryFileStorageService: @unchecked Sendable {
    static let shared = TemporaryFileStorageService()

    /// Where Tray files are kept.
    let folder: URL
    /// Where versions before 0.9.2 kept them; their files are still cleaned up from there.
    private let legacyFolder = URL(fileURLWithPath: NSTemporaryDirectory())

    init(folder: URL? = nil) {
        self.folder = folder ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NitNotch/Tray Files", isDirectory: true)
    }

    func createTempFile(for type: TempFileType) async -> URL? {
        let (data, name): (Data, String)
        switch type {
        case .data(let bytes, let suggested):
            // Only a plain file name, never a path
            let base = suggested.map { ($0 as NSString).lastPathComponent } ?? ""
            (data, name) = (bytes, ["", ".", "..", "/"].contains(base) ? "Item" : base)
        case .text(let string):
            (data, name) = (Data(string.utf8), "Text.txt")
        }
        let box = folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: box, withIntermediateDirectories: true)
            let file = box.appendingPathComponent(name)
            try data.write(to: file, options: .atomic)
            return file
        } catch {
            return nil
        }
    }

    /// Deletes a file NitNotch made (and its folder); anything elsewhere is left alone.
    func removeTemporaryFileIfNeeded(at url: URL) {
        let path = url.standardizedFileURL.path
        guard [folder, legacyFolder].contains(where: { path.hasPrefix($0.standardizedFileURL.path + "/") }) else { return }
        let box = url.deletingLastPathComponent()
        try? FileManager.default.removeItem(at: url)
        if (try? FileManager.default.contentsOfDirectory(atPath: box.path))?.isEmpty == true,
           box.standardizedFileURL != folder.standardizedFileURL, box.standardizedFileURL != legacyFolder.standardizedFileURL {
            try? FileManager.default.removeItem(at: box)
        }
    }

    /// Deletes every Tray file except those at `keeping` (paths), with their folders.
    func sweep(keeping: Set<String>) {
        let fm = FileManager.default
        guard let boxes = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        for box in boxes {
            let files = (try? fm.contentsOfDirectory(at: box, includingPropertiesForKeys: nil)) ?? []
            if files.allSatisfy({ !keeping.contains($0.standardizedFileURL.path) }) {
                try? fm.removeItem(at: box)
            }
        }
    }
}
