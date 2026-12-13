// Renders NitNotch's app icon and menu bar mark.
// Usage: swift scripts/render_icon.swift <output dir>
// A black notch at the top of a dark tile, with a record dropping out of it.

import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func save(_ image: CGImage, _ name: String) {
    let url = out.appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

func context(_ px: Int) -> CGContext {
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // Work in a 1024 canvas with y pointing down
    let s = CGFloat(px) / 1024
    ctx.translateBy(x: 0, y: CGFloat(px))
    ctx.scaleBy(x: s, y: -s)
    ctx.interpolationQuality = .high
    return ctx
}

/// Apple's continuous-corner tile on the 1024 icon grid.
func tilePath() -> CGPath {
    let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
    return NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185).cgPath
}

/// The notch: flush with the tile's top edge, small flares, round bottom corners.
func notchPath(width: CGFloat, height: CGFloat, top: CGFloat, flare: CGFloat, radius: CGFloat) -> CGPath {
    let p = CGMutablePath()
    let minX = 512 - width / 2, maxX = 512 + width / 2, bottom = top + height
    p.move(to: CGPoint(x: minX - flare, y: top))
    p.addQuadCurve(to: CGPoint(x: minX, y: top + flare), control: CGPoint(x: minX, y: top))
    p.addLine(to: CGPoint(x: minX, y: bottom - radius))
    p.addQuadCurve(to: CGPoint(x: minX + radius, y: bottom), control: CGPoint(x: minX, y: bottom))
    p.addLine(to: CGPoint(x: maxX - radius, y: bottom))
    p.addQuadCurve(to: CGPoint(x: maxX, y: bottom - radius), control: CGPoint(x: maxX, y: bottom))
    p.addLine(to: CGPoint(x: maxX, y: top + flare))
    p.addQuadCurve(to: CGPoint(x: maxX + flare, y: top), control: CGPoint(x: maxX, y: top))
    p.closeSubpath()
    return p
}

func renderIcon(px: Int) -> CGImage {
    let ctx = context(px)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!

    // Drop shadow under the tile, as macOS icons have
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.35))
    ctx.addPath(tilePath()); ctx.setFillColor(color(0x0B0A0F)); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tilePath()); ctx.clip()
    // Tile: ink, a touch lighter at the top
    let bg = CGGradient(colorsSpace: space, colors: [color(0x221E29), color(0x0B0A0F)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])

    // The record's colour spills onto the tile like the aura around the notch
    let aura = CGGradient(colorsSpace: space, colors: [color(0xFF4F7B, 0.75), color(0x9B6BFF, 0.35), color(0x9B6BFF, 0)] as CFArray,
                          locations: [0, 0.5, 1])!
    ctx.drawRadialGradient(aura, startCenter: CGPoint(x: 512, y: 700), startRadius: 0,
                           endCenter: CGPoint(x: 512, y: 640), endRadius: 470, options: [])

    // Record
    let center = CGPoint(x: 512, y: 468)
    let r: CGFloat = 262
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 40, color: color(0x000000, 0.55))
    ctx.addEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r))
    ctx.setFillColor(color(0x0E0D12)); ctx.fillPath()
    ctx.restoreGState()
    // Grooves
    ctx.setLineWidth(2.2)
    var gr: CGFloat = r - 18
    while gr > 112 {
        ctx.setStrokeColor(color(0xFFFFFF, gr.truncatingRemainder(dividingBy: 36) < 18 ? 0.07 : 0.035))
        ctx.strokeEllipse(in: CGRect(x: center.x - gr, y: center.y - gr, width: 2 * gr, height: 2 * gr))
        gr -= 13
    }
    // Sheen: a soft diagonal band of light across the grooves
    ctx.saveGState()
    ctx.addEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)); ctx.clip()
    let sheen = CGGradient(colorsSpace: space, colors: [color(0xFFFFFF, 0), color(0xFFFFFF, 0.12), color(0xFFFFFF, 0)] as CFArray,
                           locations: [0.3, 0.5, 0.7])!
    ctx.drawLinearGradient(sheen, start: CGPoint(x: center.x - r, y: center.y + r), end: CGPoint(x: center.x + r, y: center.y - r), options: [])
    ctx.restoreGState()
    // Label
    let lr: CGFloat = 98
    ctx.saveGState()
    ctx.addEllipse(in: CGRect(x: center.x - lr, y: center.y - lr, width: 2 * lr, height: 2 * lr)); ctx.clip()
    let label = CGGradient(colorsSpace: space, colors: [color(0xFF7A45), color(0xFF4F7B), color(0x9B6BFF)] as CFArray, locations: [0, 0.5, 1])!
    ctx.drawLinearGradient(label, start: CGPoint(x: center.x - lr, y: center.y - lr), end: CGPoint(x: center.x + lr, y: center.y + lr), options: [])
    ctx.restoreGState()
    ctx.setFillColor(color(0x0B0A0F))
    ctx.fillEllipse(in: CGRect(x: center.x - 13, y: center.y - 13, width: 26, height: 26))

    // The notch sits over the record, so it looks like the record drops out of it
    ctx.addPath(notchPath(width: 400, height: 140, top: 100, flare: 24, radius: 60))
    ctx.setFillColor(color(0x000000)); ctx.fillPath()
    ctx.restoreGState()
    return ctx.makeImage()!
}

/// Menu bar template: a notch cap and the record under it, black on clear.
func renderMenuBar(px: Int) -> CGImage {
    let ctx = context(px)
    ctx.setFillColor(color(0x000000))
    // Notch cap
    ctx.addPath(NSBezierPath(roundedRect: CGRect(x: 192, y: 96, width: 640, height: 150), xRadius: 75, yRadius: 75).cgPath)
    ctx.fillPath()
    // Record, with a gap under the cap and a hole in the middle
    let c = CGPoint(x: 512, y: 600), r: CGFloat = 330
    let disc = CGMutablePath()
    disc.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    disc.addEllipse(in: CGRect(x: c.x - 70, y: c.y - 70, width: 140, height: 140))
    ctx.addPath(disc); ctx.fillPath(using: .evenOdd)
    ctx.setBlendMode(.clear)
    ctx.addPath(NSBezierPath(roundedRect: CGRect(x: 150, y: 246, width: 724, height: 52), xRadius: 26, yRadius: 26).cgPath)
    ctx.fillPath()
    ctx.setLineWidth(34)
    ctx.strokeEllipse(in: CGRect(x: c.x - 200, y: c.y - 200, width: 400, height: 400))
    return ctx.makeImage()!
}

for (px, name) in [(16, "icon_16"), (32, "icon_16@2x"), (32, "icon_32"), (64, "icon_32@2x"), (128, "icon_128"),
                   (256, "icon_128@2x"), (256, "icon_256"), (512, "icon_256@2x"), (512, "icon_512"), (1024, "icon_512@2x")] {
    save(renderIcon(px: px), "\(name).png")
}
save(renderMenuBar(px: 18), "menubar.png")
save(renderMenuBar(px: 36), "menubar@2x.png")
save(renderIcon(px: 1024), "preview.png")
print("ok")
