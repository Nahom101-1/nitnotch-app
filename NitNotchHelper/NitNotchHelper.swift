//
//  NitNotchHelper.swift
//  NitNotchHelper
//
//  The unsandboxed side of NitNotch. It holds the Accessibility permission (so the
//  sandboxed app never needs it), reads the Dock's badges, and drives the screen and
//  keyboard brightness through the system frameworks that control them.
//

import AppKit
import ApplicationServices
import IOKit.graphics

final class NitNotchHelper: NSObject, NitNotchHelperProtocol {
    // MARK: - Accessibility

    func isAccessibilityAuthorized(with reply: @escaping (Bool) -> Void) {
        reply(AXIsProcessTrusted())
    }

    func requestAccessibilityAuthorization() {
        let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(prompt)
    }

    func ensureAccessibilityAuthorization(_ promptIfNeeded: Bool, with reply: @escaping (Bool) -> Void) {
        guard !AXIsProcessTrusted() else { return reply(true) }
        if promptIfNeeded { requestAccessibilityAuthorization() }
        // The answer settles a moment after the prompt appears
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { reply(AXIsProcessTrusted()) }
    }

    // MARK: - Dock badges

    func dockBadges(with reply: @escaping ([String: String]) -> Void) {
        guard AXIsProcessTrusted(),
              let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return reply([:]) }
        func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
            var value: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
        }
        func children(_ element: AXUIElement) -> [AXUIElement] {
            attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
        }
        var badges: [String: String] = [:]
        // The Dock's icons are list items; each one with a badge has an AXStatusLabel
        for list in children(AXUIElementCreateApplication(dock.processIdentifier))
            where attribute(list, kAXRoleAttribute) as? String == kAXListRole {
            for icon in children(list) {
                guard let label = attribute(icon, "AXStatusLabel") as? String, !label.isEmpty,
                      let url = attribute(icon, kAXURLAttribute) as? URL,
                      let bundleID = Bundle(url: url)?.bundleIdentifier else { continue }
                badges[bundleID] = label
            }
        }
        reply(badges)
    }

    // MARK: - Keyboard backlight (CoreBrightness's KeyboardBrightnessClient)

    func isKeyboardBrightnessAvailable(with reply: @escaping (Bool) -> Void) {
        reply(Keyboard.shared.client != nil)
    }

    func currentKeyboardBrightness(with reply: @escaping (NSNumber?) -> Void) {
        reply(Keyboard.shared.level.map { NSNumber(value: $0) })
    }

    func setKeyboardBrightness(_ value: Float, with reply: @escaping (Bool) -> Void) {
        reply(Keyboard.shared.set(min(max(value, 0), 1)))
    }

    // MARK: - Screen brightness (DisplayServices, or IOKit on older displays)

    func isScreenBrightnessAvailable(with reply: @escaping (Bool) -> Void) {
        reply(Screen.level() != nil)
    }

    func currentScreenBrightness(with reply: @escaping (NSNumber?) -> Void) {
        reply(Screen.level().map { NSNumber(value: $0) })
    }

    func setScreenBrightness(_ value: Float, with reply: @escaping (Bool) -> Void) {
        reply(Screen.set(min(max(value, 0), 1)))
    }
}

/// The built-in display's brightness.
private enum Screen {
    private static let displayServices = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)

    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let get: Get? = displayServices.flatMap { dlsym($0, "DisplayServicesGetBrightness") }.map { unsafeBitCast($0, to: Get.self) }
    private static let put: Set? = displayServices.flatMap { dlsym($0, "DisplayServicesSetBrightness") }.map { unsafeBitCast($0, to: Set.self) }

    static func level() -> Float? {
        var value: Float = 0
        if let get, get(CGMainDisplayID(), &value) == 0 { return value }
        return withDisplayService { service in
            var level: Float = 0
            return IODisplayGetFloatParameter(service, 0, kIODisplayBrightnessKey as CFString, &level) == kIOReturnSuccess ? level : nil
        }
    }

    static func set(_ value: Float) -> Bool {
        if let put, put(CGMainDisplayID(), value) == 0 { return true }
        return withDisplayService { IODisplaySetFloatParameter($0, 0, kIODisplayBrightnessKey as CFString, value) == kIOReturnSuccess } ?? false
    }

    /// The main display's IOKit service, for displays DisplayServices doesn't drive.
    private static func withDisplayService<T>(_ body: (io_service_t) -> T?) -> T? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IODisplayConnect"), &iterator) == kIOReturnSuccess else { return nil }
        defer { IOObjectRelease(iterator) }
        let display = CGMainDisplayID()
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            let info = IODisplayCreateInfoDictionary(service, 0).takeRetainedValue() as NSDictionary
            if info[kDisplayVendorID] as? UInt32 == CGDisplayVendorNumber(display),
               info[kDisplayProductID] as? UInt32 == CGDisplayModelNumber(display) {
                return body(service)
            }
        }
        return nil
    }
}

/// The keyboard backlight, through CoreBrightness's KeyboardBrightnessClient.
private final class Keyboard {
    static let shared = Keyboard()
    private static let builtInKeyboard: UInt64 = 1

    let client: NSObject?

    private typealias Get = @convention(c) (NSObject, Selector, UInt64) -> Float
    private typealias Set = @convention(c) (NSObject, Selector, Float, UInt64) -> ObjCBool
    private let getSelector = NSSelectorFromString("brightnessForKeyboard:")
    private let setSelector = NSSelectorFromString("setBrightness:forKeyboard:")

    private init() {
        _ = Bundle(path: "/System/Library/PrivateFrameworks/CoreBrightness.framework")?.load()
        client = (NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type)?.init()
    }

    var level: Float? {
        guard let client, let get = method(getSelector, as: Get.self) else { return nil }
        return get(client, getSelector, Self.builtInKeyboard)
    }

    func set(_ value: Float) -> Bool {
        guard let client, let put = method(setSelector, as: Set.self) else { return false }
        return put(client, setSelector, value, Self.builtInKeyboard).boolValue
    }

    private func method<T>(_ selector: Selector, as type: T.Type) -> T? {
        guard let client, let cls = object_getClass(client), let found = class_getInstanceMethod(cls, selector) else { return nil }
        return unsafeBitCast(method_getImplementation(found), to: type)
    }
}
