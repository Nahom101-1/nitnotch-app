//
//  XPCHelperClient.swift
//  NitNotch
//
//  Talks to NitNotchHelper, the small unsandboxed service bundled inside the app that does
//  what the sandbox can't: Accessibility (the media keys, Dock badges) and screen and
//  keyboard brightness. Every call is async and returns a safe default if the helper is
//  unavailable or dies mid-call.
//

import AppKit

final class XPCHelperClient: @unchecked Sendable {
    static let shared = XPCHelperClient()

    private let lock = NSLock()
    private var connection: NSXPCConnection?
    private var lastAuthorization: Bool?
    private var watchTask: Task<Void, Never>?

    private init() {}

    /// The connection, made on first use and again after the helper exits.
    private func link() -> NSXPCConnection {
        lock.lock()
        defer { lock.unlock() }
        if let connection { return connection }
        let made = NSXPCConnection(serviceName: "com.nahom101.nitnotch.XPCHelper")
        made.remoteObjectInterface = NSXPCInterface(with: NitNotchHelperProtocol.self)
        let forget: @Sendable () -> Void = { [weak self] in
            guard let self else { return }
            self.lock.lock()
            self.connection = nil
            self.lock.unlock()
        }
        made.interruptionHandler = forget
        made.invalidationHandler = forget
        made.resume()
        connection = made
        return made
    }

    /// Calls the helper; `fallback` if it can't answer.
    private func call<T: Sendable>(_ fallback: T, _ body: @escaping (NitNotchHelperProtocol, @escaping (T) -> Void) -> Void) async -> T {
        await withCheckedContinuation { continuation in
            let once = Once()
            let finish: (T) -> Void = { value in once.run { continuation.resume(returning: value) } }
            let proxy = link().remoteObjectProxyWithErrorHandler { _ in finish(fallback) }
            guard let helper = proxy as? NitNotchHelperProtocol else { return finish(fallback) }
            body(helper, finish)
        }
    }

    // MARK: - Accessibility

    func isAccessibilityAuthorized() async -> Bool {
        let granted = await call(false) { helper, reply in helper.isAccessibilityAuthorized(with: reply) }
        report(granted)
        return granted
    }

    /// Asks macOS to show its Accessibility prompt (if `promptIfNeeded`) and reports the result.
    func ensureAccessibilityAuthorization(promptIfNeeded: Bool) async -> Bool {
        let granted = await call(false) { helper, reply in helper.ensureAccessibilityAuthorization(promptIfNeeded, with: reply) }
        report(granted)
        return granted
    }

    func requestAccessibilityAuthorization() {
        (link().remoteObjectProxy as? NitNotchHelperProtocol)?.requestAccessibilityAuthorization()
    }

    /// Checks every few seconds (while an onboarding or settings page waits for the user to allow it).
    func startMonitoringAccessibilityAuthorization(every interval: TimeInterval = 3) {
        stopMonitoringAccessibilityAuthorization()
        watchTask = Task.detached { [weak self] in
            while !Task.isCancelled {
                _ = await self?.isAccessibilityAuthorized()
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    func stopMonitoringAccessibilityAuthorization() {
        watchTask?.cancel()
        watchTask = nil
    }

    /// Posts `.accessibilityAuthorizationChanged` when the answer changes.
    private func report(_ granted: Bool) {
        lock.lock()
        let changed = lastAuthorization != granted
        lastAuthorization = granted
        lock.unlock()
        guard changed else { return }
        Task { @MainActor in
            NotificationCenter.default.post(name: .accessibilityAuthorizationChanged, object: nil, userInfo: ["granted": granted])
        }
    }

    // MARK: - Dock badges

    func dockBadges() async -> [String: String] {
        await call([:]) { helper, reply in helper.dockBadges(with: reply) }
    }

    // MARK: - Brightness

    func currentScreenBrightness() async -> Float? {
        await call(nil) { helper, reply in helper.currentScreenBrightness { reply($0?.floatValue) } }
    }

    func setScreenBrightness(_ value: Float) async -> Bool {
        await call(false) { helper, reply in helper.setScreenBrightness(value, with: reply) }
    }

    func currentKeyboardBrightness() async -> Float? {
        await call(nil) { helper, reply in helper.currentKeyboardBrightness { reply($0?.floatValue) } }
    }

    func setKeyboardBrightness(_ value: Float) async -> Bool {
        await call(false) { helper, reply in helper.setKeyboardBrightness(value, with: reply) }
    }
}

/// Runs a block at most once, from any thread (an XPC reply and its error handler can both fire).
private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false

    func run(_ block: () -> Void) {
        lock.lock()
        defer { lock.unlock() }
        guard !done else { return }
        done = true
        block()
    }
}

extension Notification.Name {
    /// Accessibility was granted or taken away (userInfo "granted": Bool).
    static let accessibilityAuthorizationChanged = Notification.Name("accessibilityAuthorizationChanged")
}
