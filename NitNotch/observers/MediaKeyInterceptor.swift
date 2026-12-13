//
//  MediaKeyInterceptor.swift
//  NitNotch
//
//  Takes over the volume, brightness and keyboard-light keys so their level shows in the
//  notch instead of macOS's overlay. An event tap (needs Accessibility, granted to the
//  helper) sees the keys before the system does and swallows the ones it handles.
//  Holding ⌥⇧ makes finer steps, like macOS; ⌥ alone does what's chosen in settings.
//

import AppKit
import Combine
import Defaults

/// A hardware media key, from a system-defined event's `data1`.
enum MediaKey: Int, Equatable {
    case volumeUp = 0, volumeDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7
    case keyboardLightUp = 21, keyboardLightDown = 22

    /// The key and whether this is it going down (repeats while held count as down).
    static func decode(data1: Int) -> (key: MediaKey, isDown: Bool)? {
        guard let key = MediaKey(rawValue: (data1 & 0xFFFF_0000) >> 16) else { return nil }
        return (key, (data1 & 0xFF00) >> 8 == 0xA)
    }

    enum Action: Equatable {
        case volume(steps: Float), mute
        case screen(steps: Float), keyboard(steps: Float)
        case showLevel, openSettings, ignore
    }

    /// What pressing this key does. Steps are sixteenths of the range.
    func action(option: Bool, shift: Bool, command: Bool, optionAction: OptionKeyAction) -> Action {
        if option && !shift {
            switch optionAction {
            case .openSettings: return .openSettings
            case .showHUD: return .showLevel
            case .none: return .ignore
            }
        }
        let step: Float = option && shift ? 0.25 : 1
        switch self {
        case .volumeUp: return .volume(steps: step)
        case .volumeDown: return .volume(steps: -step)
        case .mute: return .mute
        // ⌘ with the screen keys works the keyboard light, for keyboards without its keys
        case .brightnessUp: return command ? .keyboard(steps: step) : .screen(steps: step)
        case .brightnessDown: return command ? .keyboard(steps: -step) : .screen(steps: -step)
        case .keyboardLightUp: return .keyboard(steps: step)
        case .keyboardLightDown: return .keyboard(steps: -step)
        }
    }

    var settingsPane: String {
        switch self {
        case .volumeUp, .volumeDown, .mute: "com.apple.preference.sound"
        case .brightnessUp, .brightnessDown: "com.apple.preference.displays"
        case .keyboardLightUp, .keyboardLightDown: "com.apple.preference.keyboard"
        }
    }
}

final class MediaKeyInterceptor {
    static let shared = MediaKeyInterceptor()

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    /// macOS's own volume click, when "Play feedback when volume is changed" is on.
    private lazy var click = NSSound(contentsOfFile: "/System/Library/LoginPlugins/BezelServices.loginPlugin/Contents/Resources/volume.aiff",
                                     byReference: true)

    private var settingsWatch: AnyCancellable?
    private var accessWatch: NSObjectProtocol?

    private init() {}

    /// Starts or stops with the "replace the system's overlay" setting, asking for
    /// Accessibility when it's turned on, and starts once access is granted later.
    @MainActor
    func followSettings() {
        guard settingsWatch == nil else { return }
        settingsWatch = Defaults.publisher(.hudReplacement, options: []).map(\.newValue)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] on in
                Task { @MainActor in
                    guard let self else { return }
                    if on {
                        if await XPCHelperClient.shared.ensureAccessibilityAuthorization(promptIfNeeded: true) {
                            await self.start()
                        } else {
                            Defaults[.hudReplacement] = false
                        }
                    } else {
                        self.stop()
                    }
                }
            }
        accessWatch = NotificationCenter.default.addObserver(forName: .accessibilityAuthorizationChanged, object: nil,
                                                             queue: .main) { _ in
            Task { await MediaKeyInterceptor.shared.start() }
        }
        // At launch: on only if access is still there
        Task {
            guard Defaults[.hudReplacement] else { return }
            if await XPCHelperClient.shared.isAccessibilityAuthorized() {
                await start()
            } else {
                Defaults[.hudReplacement] = false
            }
        }
    }

    @MainActor func start(promptIfNeeded: Bool = false) async {
        guard tap == nil else { return }
        guard Defaults[.hudReplacement] else { return stop() }
        if !(await XPCHelperClient.shared.isAccessibilityAuthorized()) {
            guard promptIfNeeded, await XPCHelperClient.shared.ensureAccessibilityAuthorization(promptIfNeeded: true) else { return }
        }
        // NX_SYSDEFINED: media keys arrive as system-defined events
        let systemDefined = CGEventMask(1 << 14)
        tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                eventsOfInterest: systemDefined,
                                callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<MediaKeyInterceptor>.fromOpaque(context).takeUnretainedValue()
            // macOS switches a slow or interrupted tap off; switch it back on
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = me.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                return Unmanaged.passUnretained(event)
            }
            return me.handle(event) ? nil : Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else { return }
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    @MainActor func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
    }

    /// True if NitNotch handled the key (and the system shouldn't).
    private func handle(_ event: CGEvent) -> Bool {
        guard event.type.rawValue == 14, let ns = NSEvent(cgEvent: event), ns.type == .systemDefined,
              ns.subtype.rawValue == 8, let (key, isDown) = MediaKey.decode(data1: ns.data1) else { return false }
        // Only presses do anything; releases pass through as they always have
        guard isDown else { return false }
        let flags = ns.modifierFlags
        let action = key.action(option: flags.contains(.option), shift: flags.contains(.shift),
                                command: flags.contains(.command), optionAction: Defaults[.optionKeyAction])
        Task { @MainActor in self.perform(action, key: key, command: flags.contains(.command)) }
        return true
    }

    @MainActor
    private func perform(_ action: MediaKey.Action, key: MediaKey, command: Bool) {
        let step: Float = 1.0 / 16.0
        switch action {
        case .volume(let steps):
            playClick()
            steps > 0 ? VolumeManager.shared.increase(stepDivisor: 1 / steps) : VolumeManager.shared.decrease(stepDivisor: -1 / steps)
        case .mute:
            VolumeManager.shared.toggleMuteAction()
        case .screen(let steps):
            BrightnessManager.shared.setRelative(delta: step * steps)
        case .keyboard(let steps):
            KeyboardBacklightManager.shared.setRelative(delta: step * steps)
        case .showLevel:
            showLevel(for: key, command: command)
        case .openSettings:
            let pane = command && (key == .brightnessUp || key == .brightnessDown) ? "com.apple.preference.keyboard" : key.settingsPane
            if let url = URL(string: "x-apple.systempreferences:\(pane)") { NSWorkspace.shared.open(url) }
        case .ignore:
            break
        }
    }

    @MainActor
    private func showLevel(for key: MediaKey, command: Bool) {
        let coordinator = NotchCoordinator.shared
        switch key {
        case .volumeUp, .volumeDown, .mute:
            coordinator.toggleSneakPeek(status: true, type: .volume, value: CGFloat(VolumeManager.shared.rawVolume))
        case .brightnessUp where !command, .brightnessDown where !command:
            coordinator.toggleSneakPeek(status: true, type: .brightness, value: CGFloat(BrightnessManager.shared.rawBrightness))
        default:
            coordinator.toggleSneakPeek(status: true, type: .backlight, value: CGFloat(KeyboardBacklightManager.shared.rawBrightness))
        }
    }

    private func playClick() {
        guard UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["com.apple.sound.beep.feedback"] as? Int == 1,
              let click else { return }
        click.stop()
        click.play()
    }
}
