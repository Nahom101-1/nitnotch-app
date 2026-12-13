//
//  NitWindowLevel.swift
//  NitNotch
//

import AppKit

extension NSWindow.Level {
    /// Above the menu bar that slides down when the cursor reaches the top of a
    /// full-screen app (drawn at pop-up-menu level), so it can't show through the notch.
    static let nitNotch = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)
}
