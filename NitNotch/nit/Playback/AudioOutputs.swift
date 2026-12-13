//
//  AudioOutputs.swift
//  NitNotch
//
//  The Mac's sound outputs (speakers, AirPods, AirPlay, displays, USB) and switching
//  between them, for the player's output button. Switching changes where sound goes;
//  it never touches playback.
//

import AppKit
import CoreAudio

struct AudioOutput: Identifiable, Equatable {
    let id: AudioDeviceID
    let name: String
    let transport: UInt32

    /// A symbol for the kind of output.
    var symbol: String {
        switch transport {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            name.localizedCaseInsensitiveContains("airpods") ? "airpods" : "headphones"
        case kAudioDeviceTransportTypeAirPlay: "airplay.audio"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: "tv"
        case kAudioDeviceTransportTypeUSB, kAudioDeviceTransportTypeThunderbolt: "hifispeaker"
        case kAudioDeviceTransportTypeBuiltIn: "laptopcomputer"
        default: "speaker.wave.2"
        }
    }
}

enum AudioOutputs {
    /// Every device that can play sound, in the order Core Audio lists them. Aggregate and
    /// virtual devices without a name are left out.
    static func all() -> [AudioOutput] {
        devices().compactMap { id in describe(id).flatMap { $0.name.isEmpty ? nil : $0 } }
    }

    /// `id` as an output, if it is one.
    static func describe(_ id: AudioDeviceID) -> AudioOutput? {
        guard id != kAudioObjectUnknown, hasOutput(id), let name = name(of: id) else { return nil }
        return AudioOutput(id: id, name: name, transport: transport(of: id))
    }

    /// The device sound goes to now.
    static var current: AudioDeviceID? {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = system(kAudioHardwarePropertyDefaultOutputDevice)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        return status == noErr && id != kAudioObjectUnknown ? id : nil
    }

    /// Sends sound to `device`. False if macOS refused.
    @discardableResult
    static func use(_ device: AudioDeviceID) -> Bool {
        var id = device
        var address = system(kAudioHardwarePropertyDefaultOutputDevice)
        return AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil,
                                          UInt32(MemoryLayout<AudioDeviceID>.size), &id) == noErr
    }

    // MARK: - Core Audio

    private static func system(_ selector: AudioObjectPropertySelector,
                               scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func devices() -> [AudioDeviceID] {
        var address = system(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        let systemObject = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(systemObject, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(systemObject, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func hasOutput(_ id: AudioDeviceID) -> Bool {
        var address = system(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeOutput)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func name(of id: AudioDeviceID) -> String? {
        var address = system(kAudioObjectPropertyName)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &name) == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }

    private static func transport(of id: AudioDeviceID) -> UInt32 {
        var address = system(kAudioDevicePropertyTransportType)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : 0
    }
}

/// The menu the output button opens, built fresh each time so new AirPods or a display
/// plugged in a moment ago are there.
@MainActor
enum OutputMenu {
    static func show() {
        let outputs = AudioOutputs.all()
        let current = AudioOutputs.current
        let menu = NSMenu()
        let title = NSMenuItem(title: "Play sound through", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        for output in outputs {
            let item = NSMenuItem(title: output.name, action: #selector(Target.choose(_:)), keyEquivalent: "")
            item.target = Target.shared
            item.tag = Int(output.id)
            item.state = output.id == current ? .on : .off
            item.image = NSImage(systemSymbolName: output.symbol, accessibilityDescription: nil)
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Sound Settings…", action: #selector(Target.openSettings), keyEquivalent: "")
        settings.target = Target.shared
        menu.addItem(settings)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    private final class Target: NSObject {
        static let shared = Target()

        @objc func choose(_ item: NSMenuItem) {
            AudioOutputs.use(AudioDeviceID(item.tag))
        }

        @objc func openSettings() {
            if let url = URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        }
    }
}
