//
//  SnowCap.swift
//  NitNotch
//
//  Snow resting along the closed notch's bottom edge: a soft lip with gentle lumps.
//

import SwiftUI

struct SnowCap: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        let steps = 36
        for step in (0...steps).reversed() {
            let x = rect.minX + rect.width * Double(step) / Double(steps)
            let edge = min(1, min(x - rect.minX, rect.maxX - x) / 10)
            let lump = 0.55 + 0.25 * sin(x * 0.21 + 0.7) + 0.2 * sin(x * 0.53)
            path.addLine(to: CGPoint(x: x, y: rect.minY + rect.height * lump * edge))
        }
        path.closeSubpath()
        return path
    }
}
