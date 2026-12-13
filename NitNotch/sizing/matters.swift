//
//  sizeMatters.swift
//  NitNotch
//
//  Created by Harsh Vardhan  Goswami  on 05/08/24.
//

import Defaults
import Foundation
import SwiftUI

let downloadSneakSize: CGSize = .init(width: 65, height: 1)
let batterySneakSize: CGSize = .init(width: 160, height: 1)

let shadowPadding: CGFloat = 20
/// Sized to its content: the player (112 pt sleeve), the tab row and the footer, with no slack.
let openNotchSize: CGSize = .init(width: 580, height: 214)
let windowSize: CGSize = .init(width: openNotchSize.width, height: openNotchSize.height + shadowPadding)
let cornerRadiusInsets: (opened: (top: CGFloat, bottom: CGFloat), closed: (top: CGFloat, bottom: CGFloat)) = (opened: (top: 19, bottom: 24), closed: (top: 6, bottom: 14))

enum MusicPlayerImageSizes {
    static let cornerRadiusInset: (opened: CGFloat, closed: CGFloat) = (opened: 13.0, closed: 4.0)
    static let size = (opened: CGSize(width: 90, height: 90), closed: CGSize(width: 20, height: 20))
}

@MainActor func getScreenFrame(_ screenUUID: String? = nil) -> CGRect? {
    var selectedScreen = NSScreen.main

    if let uuid = screenUUID {
        selectedScreen = NSScreen.screen(withUUID: uuid)
    }
    
    if let screen = selectedScreen {
        return screen.frame
    }
    
    return nil
}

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

/// Height of the menu bar row on a display: the taller of the camera housing and the
/// menu bar itself (about 37 pt against a 32 pt notch on a 14" MacBook Pro). The open
/// notch stays pure black down to here so it reads as part of the menu bar.
@MainActor func getMenuBarHeight(screenUUID: String? = nil) -> CGFloat {
    guard let screen = screenUUID.flatMap({ NSScreen.screen(withUUID: $0) }) ?? NSScreen.main else { return 0 }
    return max(screen.safeAreaInsets.top, screen.frame.maxY - screen.visibleFrame.maxY)
}
