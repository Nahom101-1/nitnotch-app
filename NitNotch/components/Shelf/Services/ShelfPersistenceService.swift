//
//  ShelfPersistenceService.swift
//  NitNotch
//
//  Saves the Tray to Application Support/NitNotch/Shelf/items.json. One damaged item
//  doesn't lose the rest: items are read one by one if the whole file doesn't decode.
//

import Foundation

final class ShelfPersistenceService: @unchecked Sendable {
    static let shared = ShelfPersistenceService()

    private let file: URL
    /// Writes happen in order, off the main thread.
    private let queue = DispatchQueue(label: "com.nahom101.nitnotch.tray-save", qos: .utility)

    init(file: URL? = nil) {
        if let file {
            self.file = file
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            Migrations.copyShelfDirectory(in: support)
            self.file = support.appendingPathComponent("NitNotch/Shelf/items.json")
        }
        try? FileManager.default.createDirectory(at: self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .prettyPrinted
        return encoder
    }()

    @MainActor
    func load() -> [ShelfItem] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        if let items = try? Self.decoder.decode([ShelfItem].self, from: data) { return items }
        // Something in there doesn't decode: keep every item that does
        guard let entries = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return [] }
        return entries.compactMap { entry in
            (try? JSONSerialization.data(withJSONObject: entry)).flatMap { try? Self.decoder.decode(ShelfItem.self, from: $0) }
        }
    }

    @MainActor
    func save(_ items: [ShelfItem]) {
        guard let data = try? Self.encoder.encode(items) else { return }
        let file = file
        queue.async { try? data.write(to: file, options: .atomic) }
    }

    /// Waits for pending writes (at quit, and in tests).
    func flush() {
        queue.sync {}
    }
}
