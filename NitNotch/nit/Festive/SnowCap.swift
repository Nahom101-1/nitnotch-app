//
//  SnowCap.swift
//  NitNotch
//
//  Snow along the closed notch's bottom edge, with a few drips hanging from it.
//

import SwiftUI

struct SnowCap: Shape {
    /// Where the drips hang, as fractions of the width, and how far.
    private static let drips: [(x: CGFloat, length: CGFloat)] = [
        (0.88, 2.6), (0.71, 4.4), (0.55, 3), (0.34, 3.8), (0.14, 2.4),
    ]

    func path(in rect: CGRect) -> Path {
        let band: CGFloat = 2.2
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - 3, y: rect.minY + band),
                          control: CGPoint(x: rect.maxX, y: rect.minY + band))
        for drip in Self.drips {
            let x = rect.minX + rect.width * drip.x
            path.addLine(to: CGPoint(x: x + 2.2, y: rect.minY + band))
            path.addQuadCurve(to: CGPoint(x: x, y: rect.minY + band + drip.length),
                              control: CGPoint(x: x + 2.2, y: rect.minY + band + drip.length))
            path.addQuadCurve(to: CGPoint(x: x - 2.2, y: rect.minY + band),
                              control: CGPoint(x: x - 2.2, y: rect.minY + band + drip.length))
        }
        path.addLine(to: CGPoint(x: rect.minX + 3, y: rect.minY + band))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY + band))
        path.closeSubpath()
        return path
    }
}
