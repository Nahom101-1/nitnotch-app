//
//  NotchShape.swift
//  NitNotch
//
// Created by Kai Azim on 2023-08-24.
// Original source: https://github.com/MrKai77/DynamicNotchKit
// Modified by Alexander on 2025-05-18.
// Modified for NitNotch: cubic corners.

import SwiftUI

struct NotchShape: Shape {
    private var topCornerRadius: CGFloat
    private var bottomCornerRadius: CGFloat
    /// A floating pill (all corners round, not attached to the screen's edge), for Macs
    /// with a camera cutout instead of a notch.
    private let floating: Bool

    init(
        topCornerRadius: CGFloat? = nil,
        bottomCornerRadius: CGFloat? = nil,
        floating: Bool = false
    ) {
        self.topCornerRadius = topCornerRadius ?? 6
        self.bottomCornerRadius = bottomCornerRadius ?? 14
        self.floating = floating
    }

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get {
            .init(
                topCornerRadius,
                bottomCornerRadius
            )
        }
        set {
            topCornerRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    /// How far each cubic control point reaches toward the corner. 0.5 is close to a
    /// quadratic curve; higher gives the long, continuous shoulder of Apple's own shapes.
    private let smoothing: CGFloat = 0.72

    func path(in rect: CGRect) -> Path {
        if floating { return pill(in: rect) }
        let top = topCornerRadius
        let bottom = bottomCornerRadius
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))

        // Top-left: flares out from the screen edge into the side
        corner(&path,
               from: CGPoint(x: rect.minX, y: rect.minY),
               via: CGPoint(x: rect.minX + top, y: rect.minY),
               to: CGPoint(x: rect.minX + top, y: rect.minY + top))
        path.addLine(to: CGPoint(x: rect.minX + top, y: rect.maxY - bottom))
        // Bottom-left
        corner(&path,
               from: CGPoint(x: rect.minX + top, y: rect.maxY - bottom),
               via: CGPoint(x: rect.minX + top, y: rect.maxY),
               to: CGPoint(x: rect.minX + top + bottom, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - top - bottom, y: rect.maxY))
        // Bottom-right
        corner(&path,
               from: CGPoint(x: rect.maxX - top - bottom, y: rect.maxY),
               via: CGPoint(x: rect.maxX - top, y: rect.maxY),
               to: CGPoint(x: rect.maxX - top, y: rect.maxY - bottom))
        path.addLine(to: CGPoint(x: rect.maxX - top, y: rect.minY + top))
        // Top-right
        corner(&path,
               from: CGPoint(x: rect.maxX - top, y: rect.minY + top),
               via: CGPoint(x: rect.maxX - top, y: rect.minY),
               to: CGPoint(x: rect.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }

    /// The floating style: a capsule while closed that opens into a panel with large, even
    /// corners. The radius follows the height, so opening is one continuous morph. The side
    /// insets match the notch's flares, so content lines up the same in both styles.
    private func pill(in rect: CGRect) -> Path {
        let body = rect.insetBy(dx: topCornerRadius, dy: 0)
        let radius = min(body.height / 2, body.width / 2, max(bottomCornerRadius, 34))
        return Path(roundedRect: body, cornerRadius: radius, style: .continuous)
    }

    /// A cubic corner from `from` to `to` bending around `via`.
    private func corner(_ path: inout Path, from: CGPoint, via: CGPoint, to: CGPoint) {
        path.addCurve(
            to: to,
            control1: CGPoint(x: from.x + (via.x - from.x) * smoothing, y: from.y + (via.y - from.y) * smoothing),
            control2: CGPoint(x: to.x + (via.x - to.x) * smoothing, y: to.y + (via.y - to.y) * smoothing)
        )
    }
}

#Preview {
    NotchShape(topCornerRadius: 6, bottomCornerRadius: 14)
        .frame(width: 200, height: 32)
        .padding(10)
}
