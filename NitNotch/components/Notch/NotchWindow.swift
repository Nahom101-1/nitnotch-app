//
//  NotchWindow.swift
//  NitNotch
//
//  The borderless panel the notch is drawn in: transparent, above everything, on every
//  Space, never in ⌘-Tab, and dark whatever the system appearance. On the lock screen it's
//  handed to SkyLight so it can show there too.
//

import Cocoa
import Combine
import Defaults
import SkyLightWindow

final class NotchWindow: NSPanel {
    /// The notch never takes the keyboard from the app you're in, except while you type in
    /// one of its fields (the Tray's search); closing the notch hands it back.
    static var acceptsKeyboard = false

    private var onLockScreen = false
    private var recordingSetting: AnyCancellable?

    override init(contentRect: NSRect, styleMask: NSWindow.StyleMask, backing: NSWindow.BackingStoreType, defer flag: Bool) {
        super.init(contentRect: contentRect, styleMask: styleMask, backing: backing, defer: flag)
        isFloatingPanel = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovable = false
        isReleasedWhenClosed = false
        level = .nitNotch
        appearance = NSAppearance(named: .darkAqua)
        collectionBehavior = [.fullScreenAuxiliary, .stationary, .canJoinAllSpaces, .ignoresCycle]
        // "Hide from screen recordings" in settings
        recordingSetting = Defaults.publisher(.hideFromScreenRecording).sink { [weak self] change in
            self?.sharingType = change.newValue ? .none : .readWrite
        }
    }

    override var canBecomeKey: Bool { Self.acceptsKeyboard }
    override var canBecomeMain: Bool { false }

    func enableSkyLight() {
        guard !onLockScreen else { return }
        SkyLightOperator.shared.delegateWindow(self)
        onLockScreen = true
    }

    func disableSkyLight() {
        guard onLockScreen else { return }
        SkyLightOperator.shared.removeFromLockScreen(self)
        onLockScreen = false
    }
}

extension SkyLightOperator {
    /// Takes a window back out of the lock screen's Space.
    func removeFromLockScreen(_ window: NSWindow) {
        typealias Remove = @convention(c) (Int32, CFArray, CFArray) -> Int32
        guard let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_NOW),
              let symbol = dlsym(skyLight, "SLSRemoveWindowsFromSpaces") else { return }
        _ = unsafeBitCast(symbol, to: Remove.self)(connection, [window.windowNumber] as CFArray, [space] as CFArray)
    }
}
