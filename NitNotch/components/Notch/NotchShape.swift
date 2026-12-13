//
//  NotchShape.swift
//  NitNotch
//
//  The notch's outline. Attached to the top of the screen, its top corners flare outwards
//  into the edge (as the hardware notch's do) and its bottom corners round off; both are
//  long cubic curves, the continuous shoulders of Apple's own shapes rather than circle
//  arcs. Floating, it's a capsule that opens into a panel with even corners.
//

import SwiftUI

struct NotchShape: Shape {
    private var flare: CGFloat
    private var round: CGFloat
    private let floating: Bool

    init(topCornerRadius: CGFloat? = nil, bottomCornerRadius: CGFloat? = nil, floating: Bool = false) {
        flare = topCornerRadius ?? 6
        round = bottomCornerRadius ?? 14
        self.floating = floating
    }

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(flare, round) }
        set {
            flare = newValue.first
            round = newValue.second
        }
    }

    /// How far each control point reaches into the corner: 0.5 is about a circular arc,
    /// more gives a longer, softer shoulder.
    private let reach: CGFloat = 0.72

    func path(in rect: CGRect) -> Path {
        floating ? capsule(in: rect) : attached(in: rect)
    }

    /// Hangs from the top edge: flare in, down the side, round the bottom, and back.
    private func attached(in r: CGRect) -> Path {
        let inLeft = r.minX + flare, inRight = r.maxX - flare
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        curve(&p, to: CGPoint(x: inLeft, y: r.minY + flare), corner: CGPoint(x: inLeft, y: r.minY))
        p.addLine(to: CGPoint(x: inLeft, y: r.maxY - round))
        curve(&p, to: CGPoint(x: inLeft + round, y: r.maxY), corner: CGPoint(x: inLeft, y: r.maxY))
        p.addLine(to: CGPoint(x: inRight - round, y: r.maxY))
        curve(&p, to: CGPoint(x: inRight, y: r.maxY - round), corner: CGPoint(x: inRight, y: r.maxY))
        p.addLine(to: CGPoint(x: inRight, y: r.minY + flare))
        curve(&p, to: CGPoint(x: r.maxX, y: r.minY), corner: CGPoint(x: inRight, y: r.minY))
        p.closeSubpath()
        return p
    }

    /// A capsule while small, a panel with large even corners as it grows: the radius
    /// follows the height, so opening is one continuous morph. The sides are inset like the
    /// flares, so content lines up the same as in the attached shape.
    private func capsule(in r: CGRect) -> Path {
        let body = r.insetBy(dx: flare, dy: 0)
        let radius = min(body.height / 2, body.width / 2, max(round, 34))
        return Path(roundedRect: body, cornerRadius: radius, style: .continuous)
    }

    /// A cubic from the current point to `end`, bending around `corner`.
    private func curve(_ p: inout Path, to end: CGPoint, corner: CGPoint) {
        let start = p.currentPoint ?? end
        p.addCurve(to: end,
                   control1: CGPoint(x: start.x + (corner.x - start.x) * reach, y: start.y + (corner.y - start.y) * reach),
                   control2: CGPoint(x: end.x + (corner.x - end.x) * reach, y: end.y + (corner.y - end.y) * reach))
    }
}
