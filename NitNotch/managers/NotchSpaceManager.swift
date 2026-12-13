//
//  NotchSpaceManager.swift
//  NitNotch
//
//  The notch lives in a Space of its own at the highest level, above full-screen apps and
//  the menu bar's own Spaces, so it shows everywhere and nothing covers it. macOS offers
//  this only through the private CoreGraphics Services calls below.
//

import AppKit

final class NotchSpaceManager {
    static let shared = NotchSpaceManager()

    let notchSpace = NotchSpace(level: Int(Int32.max))
}

/// A private, always-shown Space. Windows added to it appear on top of every other Space.
final class NotchSpace {
    private typealias Connection = UInt
    private let id: UInt64

    /// Windows in this Space; assigning adds and removes them.
    var windows: Set<NSWindow> = [] {
        didSet {
            let gone = oldValue.subtracting(windows).map(\.windowNumber)
            let new = windows.subtracting(oldValue).map(\.windowNumber)
            if !gone.isEmpty { CGSRemoveWindowsFromSpaces(_CGSDefaultConnection(), gone as NSArray, [id] as NSArray) }
            if !new.isEmpty { CGSAddWindowsToSpaces(_CGSDefaultConnection(), new as NSArray, [id] as NSArray) }
        }
    }

    init(level: Int) {
        // Flag 1: a plain Space (other values make Finder draw desktop icons into it)
        id = CGSSpaceCreate(_CGSDefaultConnection(), 1, nil)
        CGSSpaceSetAbsoluteLevel(_CGSDefaultConnection(), id, level)
        CGSShowSpaces(_CGSDefaultConnection(), [id] as NSArray)
    }

    deinit {
        CGSHideSpaces(_CGSDefaultConnection(), [id] as NSArray)
        CGSSpaceDestroy(_CGSDefaultConnection(), id)
    }
}

// CoreGraphics Services (private; part of every macOS since 10.x)
@_silgen_name("_CGSDefaultConnection") private func _CGSDefaultConnection() -> UInt
@_silgen_name("CGSSpaceCreate") private func CGSSpaceCreate(_ cid: UInt, _ flag: Int, _ options: NSDictionary?) -> UInt64
@_silgen_name("CGSSpaceDestroy") private func CGSSpaceDestroy(_ cid: UInt, _ space: UInt64)
@_silgen_name("CGSSpaceSetAbsoluteLevel") private func CGSSpaceSetAbsoluteLevel(_ cid: UInt, _ space: UInt64, _ level: Int)
@_silgen_name("CGSAddWindowsToSpaces") private func CGSAddWindowsToSpaces(_ cid: UInt, _ windows: NSArray, _ spaces: NSArray)
@_silgen_name("CGSRemoveWindowsFromSpaces") private func CGSRemoveWindowsFromSpaces(_ cid: UInt, _ windows: NSArray, _ spaces: NSArray)
@_silgen_name("CGSShowSpaces") private func CGSShowSpaces(_ cid: UInt, _ spaces: NSArray)
@_silgen_name("CGSHideSpaces") private func CGSHideSpaces(_ cid: UInt, _ spaces: NSArray)
