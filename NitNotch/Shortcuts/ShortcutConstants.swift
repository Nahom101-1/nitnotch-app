//
//  ShortcutConstants.swift
//  NitNotch
//
//  Global keyboard shortcuts (changeable in Settings → General).
//

import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    /// Opens or closes the notch on the display under the pointer.
    static let toggleNotchOpen = Self("toggleNotchOpen", default: .init(.i, modifiers: [.command, .shift]))
    /// Shows what's playing for a moment, in the closed notch.
    static let toggleSneakPeek = Self("toggleSneakPeek", default: .init(.h, modifiers: [.command, .shift]))
}
