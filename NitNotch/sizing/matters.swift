//
//  matters.swift
//  NitNotch
//
//  The notch's sizes: the open panel, the window around it, the corner radii, and the
//  closed notch on each display (see DisplayShape and NotchGeometry).
//

import Defaults
import SwiftUI

/// The open notch, sized to its content: the player (112 pt sleeve), the tabs and the footer.
let openNotchSize = CGSize(width: 580, height: 214)
/// The window holds the open notch plus room for its shadow.
let windowSize = CGSize(width: openNotchSize.width, height: openNotchSize.height + 20)
/// Top corners flare from the screen's edge; bottom corners round the shape.
let cornerRadiusInsets: (opened: (top: CGFloat, bottom: CGFloat), closed: (top: CGFloat, bottom: CGFloat)) =
    (opened: (top: 19, bottom: 24), closed: (top: 6, bottom: 14))

/// The closed notch on a screen: its shape (real notch, matched notch or floating pill),
/// size and inset, from what the screen has at the top and the user's choices for it.
@MainActor func notchGeometry(screenUUID: String? = nil) -> NotchGeometry {
    let screen = screenUUID.flatMap { NSScreen.screen(withUUID: $0) } ?? NSScreen.main
    guard let screen else {
        return NotchGeometry(kind: .matchedNotch, size: CGSize(width: 185, height: 32), topInset: 0)
    }
    let uuid = screen.displayUUID ?? ""
    let shape = DisplayShape.of(screen)
    let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
    // A real notch keeps the height the user chose for it
    var hardwareHeight: CGFloat?
    if case .notch(let rect) = shape {
        switch Defaults[.notchHeightMode] {
        case .matchRealNotchSize: hardwareHeight = rect.height
        case .matchMenuBar: hardwareHeight = menuBar
        default: hardwareHeight = Defaults[.notchHeight]
        }
    }
    return NotchGeometry.resolve(shape: shape, style: Defaults[.notchStyles][uuid] ?? .automatic,
                                 screenWidth: screen.frame.width, menuBar: menuBar,
                                 hardwareHeight: hardwareHeight,
                                 adjust: Defaults[.notchHeightAdjust][uuid] ?? 0)
}

@MainActor func getClosedNotchSize(screenUUID: String? = nil) -> CGSize {
    notchGeometry(screenUUID: screenUUID).size
}

/// The menu bar row on a display: the taller of the camera housing and the menu bar (about
/// 37 pt against a 32 pt notch on a 14" MacBook Pro). The open notch stays black down to
/// here, so it reads as part of the menu bar.
@MainActor func getMenuBarHeight(screenUUID: String? = nil) -> CGFloat {
    guard let screen = screenUUID.flatMap(NSScreen.screen(withUUID:)) ?? NSScreen.main else { return 0 }
    return max(screen.safeAreaInsets.top, screen.frame.maxY - screen.visibleFrame.maxY)
}
