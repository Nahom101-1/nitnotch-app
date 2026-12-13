//
//  NSScreen+UUID.swift
//  NitNotch
//
//  Displays are remembered by UUID: names repeat (two "DELL U2720Q"s) and display IDs
//  change between reboots and reconnections, a display's UUID doesn't.
//

import AppKit

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    var displayUUID: String? {
        guard let displayID, let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }

    /// The connected screen with this UUID.
    @MainActor
    static func screen(withUUID uuid: String) -> NSScreen? {
        screens.first { $0.displayUUID == uuid }
    }
}
