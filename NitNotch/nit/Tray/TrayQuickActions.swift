//
//  TrayQuickActions.swift
//  NitNotch
//
//  One-click things for image and link cards: copy the text in a picture (read on this
//  Mac with Vision, nothing uploaded), copy it as a JPEG or at half size, copy a link as
//  Markdown. Text cards get theirs from SmartText.
//

import AppKit
import Vision

enum TrayQuickAction: String, CaseIterable, Identifiable {
    case copyText, copyJPEG, copyHalfSize, copyMarkdownLink

    var id: Self { self }

    var title: String {
        switch self {
        case .copyText: "Copy Text in Image"
        case .copyJPEG: "Copy as JPEG"
        case .copyHalfSize: "Copy at Half Size"
        case .copyMarkdownLink: "Copy as Markdown Link"
        }
    }

    @MainActor
    static func available(for item: ShelfItem) -> [TrayQuickAction] {
        switch item.kind {
        case .link: return [.copyMarkdownLink]
        case .text: return []
        case .file:
            let ext = item.fileURL?.pathExtension.lowercased() ?? ""
            return ["png", "jpg", "jpeg", "heic", "tiff", "gif", "webp"].contains(ext) ? [.copyText, .copyJPEG, .copyHalfSize] : []
        }
    }

    /// Runs the action; returns what the card should briefly say ("Copied", "No text found").
    @MainActor
    func run(on item: ShelfItem) async -> String {
        switch self {
        case .copyMarkdownLink:
            guard case .link(let url) = item.kind else { return "Nothing to copy" }
            TrayActions.copyText("[\(url.host() ?? url.absoluteString)](\(url.absoluteString))")
            return "Copied"
        case .copyText, .copyJPEG, .copyHalfSize:
            guard let url = ShelfStateViewModel.shared.resolveAndUpdateBookmark(for: item) else { return "Can't open it" }
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            guard let image = NSImage(contentsOf: url), let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
            else { return "Can't open it" }
            switch self {
            case .copyText:
                let text = await Self.recognizeText(in: cgImage)
                guard !text.isEmpty else { return "No text found" }
                TrayActions.copyText(text)
                return "Copied text"
            case .copyJPEG:
                guard let data = Self.encode(cgImage, scale: 1, as: .jpeg) else { return "Couldn't convert" }
                Self.copyImageData(data, type: .init("public.jpeg"))
                return "Copied JPEG"
            default:
                guard let data = Self.encode(cgImage, scale: 0.5, as: .png) else { return "Couldn't resize" }
                Self.copyImageData(data, type: .png)
                return "Copied"
            }
        }
    }

    /// Text in the picture, top to bottom, recognised on this Mac.
    nonisolated static func recognizeText(in image: CGImage) async -> String {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                // Results are read after perform returns, so the continuation resumes exactly once
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil else {
                    continuation.resume(returning: "")
                    return
                }
                let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                continuation.resume(returning: lines.joined(separator: "\n"))
            }
        }
    }

    nonisolated static func encode(_ image: CGImage, scale: CGFloat, as type: NSBitmapImageRep.FileType) -> Data? {
        let width = max(1, Int(CGFloat(image.width) * scale)), height = max(1, Int(CGFloat(image.height) * scale))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        if type == .jpeg {
            // JPEG has no transparency: put it on white rather than black
            context.setFillColor(.white)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let scaled = context.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: scaled).representation(using: type, properties: type == .jpeg ? [.compressionFactor: 0.85] : [:])
    }

    @MainActor
    private static func copyImageData(_ data: Data, type: NSPasteboard.PasteboardType) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setData(data, forType: type)
        if let image = NSImage(data: data), let tiff = image.tiffRepresentation {
            pasteboard.setData(tiff, forType: .tiff)
        }
        ClipboardWatcher.shared.noteOwnCopy()
        Metrics.shared.count(.clipsRecopied)
    }
}
