//
//  DisplayShape.swift
//  NitNotch
//
//  What's at the top of a screen, and so what NitNotch draws there:
//  - a camera notch (MacBook Air and Pro from 2021): NitNotch grows out of the real notch;
//  - a small camera cutout (the OLED MacBook Pro, 2026, where macOS has its own Dynamic
//    Island): NitNotch floats as a pill around the camera;
//  - nothing (MacBook Neo, older Macs, iMacs, external displays): NitNotch draws a notch
//    that matches a MacBook's, attached to the top edge.
//  It's worked out from the screen's geometry, never from a model name, so Macs that don't
//  exist yet are handled by what their screen looks like.
//

import AppKit
import Defaults

enum DisplayShape: Equatable {
    /// A camera notch; the rect is the notch in screen coordinates.
    case notch(CGRect)
    /// A small camera cutout (hole-punch) in the menu bar.
    case cameraCutout(CGRect)
    /// Nothing cut into the screen.
    case none

    /// Notches are wide (185 pt on a 14" MacBook Pro); a hole-punch around a camera is far narrower.
    static let minimumNotchWidth: CGFloat = 150

    static func detect(frame: CGRect, safeTop: CGFloat, auxLeft: CGRect?, auxRight: CGRect?) -> DisplayShape {
        guard safeTop > 0 else { return .none }
        guard let auxLeft, let auxRight else {
            // Something is cut out but macOS doesn't say where: assume a centred camera
            let side = safeTop
            return .cameraCutout(CGRect(x: frame.midX - side / 2, y: frame.maxY - safeTop, width: side, height: safeTop))
        }
        let gap = frame.width - auxLeft.width - auxRight.width
        let rect = CGRect(x: frame.minX + auxLeft.width, y: frame.maxY - safeTop, width: max(gap, 0), height: safeTop)
        return gap >= minimumNotchWidth ? .notch(rect) : .cameraCutout(rect)
    }

    @MainActor
    static func of(_ screen: NSScreen) -> DisplayShape {
        detect(frame: screen.frame, safeTop: screen.safeAreaInsets.top,
               auxLeft: screen.auxiliaryTopLeftArea, auxRight: screen.auxiliaryTopRightArea)
    }

    var label: String {
        switch self {
        case .notch: "Camera notch"
        case .cameraCutout: "Camera cutout"
        case .none: "No notch"
        }
    }
}

/// How NitNotch draws itself on a screen; "automatic" follows the screen's shape.
enum NotchStyle: String, CaseIterable, Identifiable, Defaults.Serializable {
    case automatic, notch, pill

    var id: String { rawValue }

    var label: String {
        switch self {
        case .automatic: "Automatic"
        case .notch: "Notch"
        case .pill: "Floating pill"
        }
    }
}

extension Defaults.Keys {
    /// Per display (by display UUID): the style chosen instead of automatic.
    static let notchStyles = Key<[String: NotchStyle]>("notchStyles", default: [:])
    /// Per display: points added to or taken from the height, -4…4.
    static let notchHeightAdjust = Key<[String: Double]>("notchHeightAdjust", default: [:])
}
