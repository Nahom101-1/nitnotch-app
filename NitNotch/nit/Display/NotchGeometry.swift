//
//  NotchGeometry.swift
//  NitNotch
//
//  The size and placement of NitNotch's closed notch on one screen, from its shape and
//  the chosen style. Pure, so every kind of screen can be tested without having one.
//

import CoreGraphics

struct NotchGeometry: Equatable {
    enum Kind: Equatable {
        /// Grows out of the screen's own notch.
        case hardwareNotch
        /// NitNotch's notch on a screen without one, attached to the top edge.
        case matchedNotch
        /// A capsule floating just below the top edge.
        case pill
    }

    var kind: Kind
    /// The closed notch's size.
    var size: CGSize
    /// Gap between the top of the screen and the top of the shape (pills float).
    var topInset: CGFloat

    /// Width as a share of the screen: Apple's notch is 185 pt on a 1512 pt 14" and 220 pt on
    /// a 1728 pt 16", about an eighth.
    static let widthRatio: CGFloat = 0.125
    static let matchedWidth: ClosedRange<CGFloat> = 160...240
    /// A resting Dynamic Island: wide enough for a glyph either side of the camera.
    static let pillWidth: CGFloat = 126
    static let pillInset: CGFloat = 3

    /// - Parameters:
    ///   - menuBar: the screen's menu bar height (`frame.maxY - visibleFrame.maxY`).
    ///   - hardwareHeight: the height to use for a real notch (the user's notch-height setting).
    ///   - adjust: the user's fine-tune for this display, -4…4 pt.
    static func resolve(shape: DisplayShape, style: NotchStyle, screenWidth: CGFloat, menuBar: CGFloat,
                        hardwareHeight: CGFloat? = nil, adjust: CGFloat = 0) -> NotchGeometry {
        let adjust = min(max(adjust, -4), 4)
        // A menu bar that's hidden (full screen, auto-hide) reports 0; size as if it showed
        let bar = menuBar > 0 ? min(max(menuBar, 22), 40) : 24

        switch (style, shape) {
        case (.pill, _), (.automatic, .cameraCutout):
            let height = bar - 2 * pillInset + adjust
            var width = pillWidth
            // The camera always sits inside the pill, with room either side
            if case .cameraCutout(let cutout) = shape { width = max(width, cutout.width + 2 * height) }
            return NotchGeometry(kind: .pill, size: CGSize(width: width, height: height), topInset: pillInset)
        case (_, .notch(let rect)):
            // A hair wider than the cutout so its anti-aliased edges never show
            return NotchGeometry(kind: .hardwareNotch,
                                 size: CGSize(width: rect.width + 4, height: (hardwareHeight ?? rect.height) + adjust),
                                 topInset: 0)
        default:
            let width = min(max((screenWidth * widthRatio).rounded(), matchedWidth.lowerBound), matchedWidth.upperBound)
            return NotchGeometry(kind: .matchedNotch, size: CGSize(width: width, height: bar + adjust), topInset: 0)
        }
    }
}
