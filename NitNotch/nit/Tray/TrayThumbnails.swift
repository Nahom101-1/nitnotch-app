//
//  TrayThumbnails.swift
//  NitNotch
//
//  Card previews for files: Quick Look renders them (images, PDFs, documents, videos)
//  off the main thread, and they're kept in a small cache so scrolling doesn't redo work.
//

import AppKit
import QuickLookThumbnailing

@MainActor
enum TrayThumbnails {
    private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 150
        return cache
    }()

    /// A preview for a file item at the card's size, or nil for text, links and failures.
    static func thumbnail(for item: ShelfItem, side: CGFloat) async -> NSImage? {
        guard case .file = item.kind, let url = ShelfStateViewModel.shared.resolveFileURL(for: item) else { return nil }
        let key = "\(url.path)|\(Int(side))" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side),
                                                   scale: NSScreen.main?.backingScaleFactor ?? 2,
                                                   representationTypes: .thumbnail)
        guard let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
        else { return nil }
        let image = representation.nsImage
        cache.setObject(image, forKey: key)
        return image
    }
}
