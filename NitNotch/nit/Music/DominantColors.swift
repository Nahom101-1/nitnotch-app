//
//  DominantColors.swift
//  NitNotch
//
//  k-means over a downsampled cover: the raw colour clusters that both the
//  aura and the cover palette are built from.
//

import AppKit

struct ColorCluster {
    let color: NSColor
    /// Share of the cover's pixels in this cluster, 0...1.
    let weight: Double
}

extension NSImage {
    /// Finds `count` colour clusters (largest first) off the main thread and calls
    /// `completion` on the main queue. Neutral clusters are kept.
    func colorClusters(count: Int, completion: @escaping ([ColorCluster]) -> Void) {
        guard let cgImage = cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            completion([])
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let clusters = Self.kMeans(cgImage, count: count)
            DispatchQueue.main.async { completion(clusters) }
        }
    }

    static func kMeans(_ image: CGImage, count: Int) -> [ColorCluster] {
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let context = CGContext(
            data: &pixels, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return [] }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))

        var samples: [SIMD3<Double>] = []
        samples.reserveCapacity(side * side)
        for i in stride(from: 0, to: pixels.count, by: 4) where pixels[i + 3] > 128 {
            samples.append(SIMD3(Double(pixels[i]), Double(pixels[i + 1]), Double(pixels[i + 2])) / 255)
        }
        guard samples.count >= count else { return [] }

        // Deterministic seeding spread across the sample list keeps a song's colours stable
        var centers = (0..<count).map { samples[$0 * samples.count / count] }
        var assignment = [Int](repeating: 0, count: samples.count)
        for _ in 0..<10 {
            for (i, s) in samples.enumerated() {
                var best = 0
                var bestDistance = Double.infinity
                for (c, center) in centers.enumerated() {
                    let d = s - center
                    let distance = (d * d).sum()
                    if distance < bestDistance { bestDistance = distance; best = c }
                }
                assignment[i] = best
            }
            var sums = [SIMD3<Double>](repeating: .zero, count: count)
            var sizes = [Int](repeating: 0, count: count)
            for (i, s) in samples.enumerated() {
                sums[assignment[i]] += s
                sizes[assignment[i]] += 1
            }
            for c in 0..<count where sizes[c] > 0 {
                centers[c] = sums[c] / Double(sizes[c])
            }
        }

        var sizes = [Int](repeating: 0, count: count)
        for a in assignment { sizes[a] += 1 }
        return zip(centers, sizes)
            .filter { $0.1 > 0 }
            .sorted { $0.1 > $1.1 }
            .map { center, size in
                ColorCluster(
                    color: NSColor(srgbRed: center.x, green: center.y, blue: center.z, alpha: 1),
                    weight: Double(size) / Double(samples.count)
                )
            }
    }
}

extension NSColor {
    /// Hue, saturation, brightness in sRGB.
    var hsb: (h: CGFloat, s: CGFloat, b: CGFloat) {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        (usingColorSpace(.sRGB) ?? self).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return (h, s, b)
    }

    /// WCAG relative luminance.
    var relativeLuminance: Double {
        let c = usingColorSpace(.sRGB) ?? self
        func channel(_ v: CGFloat) -> Double {
            let v = Double(v)
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(c.redComponent) + 0.7152 * channel(c.greenComponent) + 0.0722 * channel(c.blueComponent)
    }
}

enum AuraColors {
    /// Brightened saturated clusters for the glow; near-neutral ones would read as fog.
    static func from(_ clusters: [ColorCluster], count: Int = 3) -> [NSColor] {
        let colorful = clusters.compactMap { cluster -> NSColor? in
            let (h, s, b) = cluster.color.hsb
            guard s >= 0.3, b >= 0.15 else { return nil }
            return NSColor(hue: h, saturation: min(s * 1.1, 1), brightness: max(b, 0.7), alpha: 1)
        }
        return colorful.isEmpty ? [] : (0..<count).map { colorful[$0 % colorful.count] }
    }
}
