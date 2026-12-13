//
//  VolumeManager.swift
//  NitNotch
//
//  The system output volume: reads it, follows it, and changes it for the volume keys and
//  the notch's slider. It uses the device's "virtual main volume", the control the menu bar
//  slider uses (one value for all channels), and re-attaches when the output device
//  changes, so switching to headphones keeps working.
//

import AudioToolbox
import Combine
import CoreAudio

@MainActor
final class VolumeManager: ObservableObject {
    static let shared = VolumeManager()

    /// 0…1.
    @Published private(set) var rawVolume: Float = 0
    @Published private(set) var isMuted = false
    /// Where sound goes now, for the player's output button.
    @Published private(set) var output: AudioOutput?

    /// One press of a volume key: a sixteenth, like macOS.
    private let step: Float = 1.0 / 16.0
    /// Devices without a mute control are muted by setting 0; this is what to go back to.
    private var volumeBeforeMute: Float = 0.25
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var deviceListeners: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []

    private init() {
        var defaultOutput = Self.address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultOutput, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.attachToDefaultDevice() }
        }
        attachToDefaultDevice()
    }

    // MARK: - Controls

    /// `stepDivisor` > 1 makes finer steps (⌥⇧ with the keys, a trackpad scroll).
    func increase(stepDivisor: Float = 1) { nudge(by: step / max(stepDivisor, 0.25)) }
    func decrease(stepDivisor: Float = 1) { nudge(by: -step / max(stepDivisor, 0.25)) }

    func toggleMuteAction() {
        let muting = !isMuted
        if hasMute {
            setMute(muting)
        } else if muting {
            volumeBeforeMute = max(rawVolume, 0.05)
            setVolume(0)
        } else {
            setVolume(volumeBeforeMute)
        }
        read()
        showHUD(muting ? 0 : rawVolume)
    }

    /// Sets the volume; above 0 also unmutes, and 0 mutes.
    func setAbsolute(_ value: Float) {
        let level = min(max(value, 0), 1)
        if hasMute, isMuted != (level == 0) { setMute(level == 0) }
        setVolume(level)
        read()
    }

    private func nudge(by delta: Float) {
        setAbsolute((readVolume() ?? rawVolume) + delta)
        showHUD(isMuted ? 0 : rawVolume)
    }

    private func showHUD(_ level: Float) {
        NotchCoordinator.shared.toggleSneakPeek(status: true, type: .volume, value: CGFloat(level))
    }

    // MARK: - Following the device

    private func attachToDefaultDevice() {
        for (var address, block) in deviceListeners {
            AudioObjectRemovePropertyListenerBlock(device, &address, .main, block)
        }
        deviceListeners = []
        device = Self.defaultOutputDevice()
        output = AudioOutputs.describe(device)
        guard device != kAudioObjectUnknown else { return }
        for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute] {
            var address = Self.address(selector)
            guard AudioObjectHasProperty(device, &address) else { continue }
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                MainActor.assumeIsolated { self?.read() }
            }
            if AudioObjectAddPropertyListenerBlock(device, &address, .main, block) == noErr {
                deviceListeners.append((address, block))
            }
        }
        read()
    }

    private func read() {
        if let level = readVolume(), level != rawVolume { rawVolume = level }
        let muted = hasMute ? readMute() : rawVolume == 0
        if muted != isMuted { isMuted = muted }
    }

    // MARK: - Core Audio

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func defaultOutputDevice() -> AudioObjectID {
        var address = address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        return status == noErr ? id : AudioObjectID(kAudioObjectUnknown)
    }

    /// A Core Audio property of the output device, read as a value of `Value`'s layout.
    private func property<Value: BitwiseCopyable>(_ selector: AudioObjectPropertySelector, as initial: Value) -> Value? {
        var address = Self.address(selector)
        guard device != kAudioObjectUnknown, AudioObjectHasProperty(device, &address) else { return nil }
        var value = initial
        var size = UInt32(MemoryLayout<Value>.size)
        let status = withUnsafeMutableBytes(of: &value) { AudioObjectGetPropertyData(device, &address, 0, nil, &size, $0.baseAddress!) }
        return status == noErr ? value : nil
    }

    private func setProperty<Value: BitwiseCopyable>(_ selector: AudioObjectPropertySelector, _ value: Value) {
        var address = Self.address(selector)
        var settable: DarwinBoolean = false
        guard device != kAudioObjectUnknown, AudioObjectHasProperty(device, &address),
              AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue else { return }
        withUnsafeBytes(of: value) { bytes in
            _ = AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(bytes.count), bytes.baseAddress!)
        }
    }

    private func readVolume() -> Float? { property(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, as: Float32(0)) }
    private func setVolume(_ level: Float) { setProperty(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, Float32(level)) }
    private var hasMute: Bool { property(kAudioDevicePropertyMute, as: UInt32(0)) != nil }
    private func readMute() -> Bool { (property(kAudioDevicePropertyMute, as: UInt32(0)) ?? 0) != 0 }
    private func setMute(_ muted: Bool) { setProperty(kAudioDevicePropertyMute, UInt32(muted ? 1 : 0)) }
}
