//
//  AppIcons.swift
//  NitNotch
//

import AppKit

/// An installed app's icon, at a size good for the player's sleeve (a song with no cover).
func AppIconAsNSImage(for bundleID: String) -> NSImage? {
    guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
    let icon = NSWorkspace.shared.icon(forFile: app.path)
    icon.size = NSSize(width: 256, height: 256)
    return icon
}
