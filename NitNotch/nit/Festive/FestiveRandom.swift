//
//  FestiveRandom.swift
//  NitNotch
//
//  Steady pseudo-random numbers for the Christmas drawings: the same seed always gives
//  the same flake, bulb or piece of confetti, so nothing has to be stored per frame.
//

import SwiftUI

enum FestiveRandom {
    /// A number in 0..<1 for a seed.
    static func unit(_ seed: Double) -> Double {
        let value = sin(seed * 12.9898 + 78.233) * 43758.5453
        return value - floor(value)
    }

    /// A number in `range` for a seed.
    static func value(_ seed: Double, in range: ClosedRange<Double>) -> Double {
        range.lowerBound + (range.upperBound - range.lowerBound) * unit(seed)
    }
}

extension NitTheme {
    /// The Christmas lights: the notch's own coral, mint, ember and sky, and a warm gold.
    static let festiveBulbs: [Color] = [coral, mint, ember, sky, gold]
    static let gold = Color(hex: 0xFFD27A)
    static let pine = Color(hex: 0x1F7A4A)
}
