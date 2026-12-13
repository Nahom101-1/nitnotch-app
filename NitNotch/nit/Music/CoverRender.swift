//
//  CoverRender.swift
//  NitNotch
//
//  Everything the player draws from a cover, prepared once per artwork off the
//  main thread: a small copy for the sleeve and record, the blurred wash texture,
//  and the colour clusters. It lands on the main thread in one update, so the
//  sleeve flip never shares its frames with image decoding.
//

import AppKit
import CoreImage

struct CoverRender {
    /// The `MusicManager.albumArt` instance this was made from.
    let source: ObjectIdentifier
    /// 256 px copy: the sleeve is 128 pt, so this is sharp at 2× and cheap to animate.
    let thumbnail: NSImage
    /// 64 px blur behind the player.
    let texture: NSImage?
    let clusters: [ColorCluster]

    private static let context = CIContext(options: [.cacheIntermediates: false])

    /// Call off the main thread.
    static func make(from art: NSImage) -> CoverRender? {
        guard let cg = art.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        // Square it first: video and podcast art is often 16:9 and would squash on the sleeve
        let full = CIImage(cgImage: cg)
        let side = min(full.extent.width, full.extent.height)
        let input = full
            .cropped(to: CGRect(x: full.extent.midX - side / 2, y: full.extent.midY - side / 2, width: side, height: side))
            .transformed(by: CGAffineTransform(translationX: -(full.extent.midX - side / 2), y: -(full.extent.midY - side / 2)))
        let longest = max(side, 1)

        let thumb = input.transformed(by: scale(to: 256, longest: longest))
        guard let thumbCG = context.createCGImage(thumb, from: thumb.extent) else { return nil }

        // Blur radius is relative to this 64 px copy, so it's cheap and still very soft
        let small = input.transformed(by: scale(to: 64, longest: longest))
        let blurred = small.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 6])
            .cropped(to: small.extent)
        let textureCG = context.createCGImage(blurred, from: small.extent)

        return CoverRender(
            source: ObjectIdentifier(art),
            thumbnail: NSImage(cgImage: thumbCG, size: NSSize(width: 128, height: 128)),
            texture: textureCG.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) },
            clusters: NSImage.kMeans(thumbCG, count: 4)
        )
    }

    private static func scale(to side: CGFloat, longest: CGFloat) -> CGAffineTransform {
        let factor = min(side / longest, 1)
        return CGAffineTransform(scaleX: factor, y: factor)
    }
}
