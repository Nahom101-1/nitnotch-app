//
//  Color+AccentColor.swift
//  NitNotch
//
//  The accent colour: the one chosen in Settings → Look, or the system's.
//

import Defaults
import SwiftUI

extension NSColor {
    static var effectiveAccent: NSColor {
        guard Defaults[.useCustomAccentColor], let data = Defaults[.customAccentColorData],
              let chosen = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data) else { return .controlAccentColor }
        return chosen
    }
}

extension Color {
    static var effectiveAccent: Color { Color(nsColor: .effectiveAccent) }
}
