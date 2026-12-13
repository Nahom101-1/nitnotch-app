//
//  NitNotchHelperProtocol.swift
//  NitNotchHelper
//
//  What the helper does for NitNotch, over XPC. Shared by the app and the helper; both
//  ship in the same bundle, so the two sides always match.
//

import Foundation

@objc protocol NitNotchHelperProtocol {
    // Accessibility (the media key takeover and Dock badges need it)
    func isAccessibilityAuthorized(with reply: @escaping (Bool) -> Void)
    func requestAccessibilityAuthorization()
    func ensureAccessibilityAuthorization(_ promptIfNeeded: Bool, with reply: @escaping (Bool) -> Void)

    // Keyboard backlight
    func isKeyboardBrightnessAvailable(with reply: @escaping (Bool) -> Void)
    func currentKeyboardBrightness(with reply: @escaping (NSNumber?) -> Void)
    func setKeyboardBrightness(_ value: Float, with reply: @escaping (Bool) -> Void)

    // Built-in screen brightness
    func isScreenBrightnessAvailable(with reply: @escaping (Bool) -> Void)
    func currentScreenBrightness(with reply: @escaping (NSNumber?) -> Void)
    func setScreenBrightness(_ value: Float, with reply: @escaping (Bool) -> Void)

    /// The red badges on Dock icons ("3", "•"), by app bundle ID.
    func dockBadges(with reply: @escaping ([String: String]) -> Void)
}
