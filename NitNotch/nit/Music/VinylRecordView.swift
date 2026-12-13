//
//  VinylRecordView.swift
//  NitNotch
//
//  A record that turns at 33⅓ rpm while playing and eases to a stop on pause.
//

import SwiftUI

struct VinylRecordView: View {
    let art: NSImage
    let isPlaying: Bool
    /// Groove count; the mini glyph record uses fewer.
    var grooves: Int = 14
    /// Vinyl colour; the player tints it toward the cover.
    var tint: Color = Color(white: 0.06)

    var body: some View {
        SpinningRecord(face: RecordFace(art: art, grooves: grooves, tint: tint),
                       spinning: isPlaying && NitMotion.allowsAmbientMotion)
            .aspectRatio(1, contentMode: .fit)
    }
}

/// The face is drawn once into a layer and Core Animation turns it, so spinning costs NitNotch
/// no work per frame (a SwiftUI timeline at 30-60 fps re-laid-out the window every frame).
private struct SpinningRecord: NSViewRepresentable {
    let face: RecordFace
    let spinning: Bool

    func makeNSView(context: Context) -> RecordLayerView { RecordLayerView() }

    func updateNSView(_ view: RecordLayerView, context: Context) {
        view.face = face
        view.spinning = spinning
    }
}

private final class RecordLayerView: NSView {
    private let disc = CALayer()
    private var rendered: (face: RecordFace, side: CGFloat, scale: CGFloat)?

    var face: RecordFace? { didSet { if face != oldValue { needsLayout = true } } }
    var spinning = false { didSet { if spinning != oldValue { updateSpin() } } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        // Layer-hosting: NitNotch owns this layer tree, AppKit leaves its geometry alone
        layer = CALayer()
        wantsLayer = true
        layer?.addSublayer(disc)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let side = min(bounds.width, bounds.height)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        disc.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        disc.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
        render(side: side)
    }

    private func render(side: CGFloat) {
        guard let face, side > 0 else { return }
        let scale = window?.backingScaleFactor ?? 2
        if let done = rendered, done.face == face, done.side == side, done.scale == scale { return }
        let renderer = ImageRenderer(content: face.frame(width: side, height: side))
        renderer.scale = scale
        renderer.isOpaque = false
        guard let image = renderer.cgImage else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        disc.contents = image
        disc.contentsScale = scale
        CATransaction.commit()
        rendered = (face, side, scale)
    }

    /// The angle the record shows right now, mid-animation included.
    private var currentAngle: CGFloat {
        (disc.presentation()?.value(forKeyPath: "transform.rotation.z") as? CGFloat)
            ?? (disc.value(forKeyPath: "transform.rotation.z") as? CGFloat) ?? 0
    }

    private func setAngle(_ angle: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        disc.setValue(angle, forKeyPath: "transform.rotation.z")
        CATransaction.commit()
    }

    private func updateSpin() {
        let angle = currentAngle
        disc.removeAllAnimations()
        setAngle(angle)
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.fromValue = angle
        if spinning {
            // Negative z is clockwise in an unflipped layer
            turn.toValue = angle - 2 * .pi
            turn.duration = NitTheme.vinylSecondsPerRevolution
            turn.repeatCount = .infinity
            disc.add(turn, forKey: "spin")
        } else {
            // Wind down: a little under a quarter turn, easing out
            let end = angle - .pi * 0.45
            turn.toValue = end
            turn.duration = 1.2
            turn.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.6, 0.35, 1)
            setAngle(end)
            disc.add(turn, forKey: "stop")
        }
    }
}

/// The record itself, without rotation. Equatable so it is redrawn only when it changes.
private struct RecordFace: View, Equatable {
    let art: NSImage
    let grooves: Int
    let tint: Color

    static func == (a: RecordFace, b: RecordFace) -> Bool {
        a.art === b.art && a.grooves == b.grooves && a.tint == b.tint
    }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                Canvas { context, canvasSize in
                    let rect = CGRect(origin: .zero, size: canvasSize)
                    context.fill(Path(ellipseIn: rect), with: .color(tint))
                    let center = CGPoint(x: rect.midX, y: rect.midY)
                    let outer = rect.width / 2
                    let inner = outer * 0.38
                    for i in 0..<grooves {
                        let r = inner + (outer - inner) * (Double(i) + 0.5) / Double(grooves)
                        let ring = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
                        context.stroke(ring, with: .color(.white.opacity(i.isMultiple(of: 3) ? 0.09 : 0.045)), lineWidth: 0.6)
                    }
                    // A sheen wedge makes the rotation readable
                    var sheen = Path()
                    sheen.move(to: center)
                    sheen.addArc(center: center, radius: outer, startAngle: .degrees(-35), endAngle: .degrees(-10), clockwise: false)
                    sheen.closeSubpath()
                    context.fill(sheen, with: .color(.white.opacity(0.05)))
                }
                Image(nsImage: art)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size * 0.36, height: size * 0.36)
                    .clipShape(Circle())
                Circle()
                    .fill(Color.black)
                    .frame(width: size * 0.04, height: size * 0.04)
            }
            .frame(width: size, height: size)
        }
    }
}
