//
//  BluetoothAudioManager.swift
//  NitNotch
//
//  Announces Bluetooth audio devices (AirPods, headphones, speakers) as they
//  connect. Battery level has no public API, so only the name is shown.
//

import Combine
import CoreBluetooth
import Defaults
import Foundation
import IOBluetooth

@MainActor
final class BluetoothAudioManager: NSObject, ObservableObject {
    static let shared = BluetoothAudioManager()

    struct Connection: Equatable {
        let name: String
        let date: Date
    }

    /// Set when an audio device connects; cleared after the glyph's display time.
    @Published private(set) var recentConnection: Connection?

    private var connectNotification: IOBluetoothUserNotification?
    private var clearTask: Task<Void, Never>?
    private let displayDuration: TimeInterval = 4
    /// Devices already connected at launch would otherwise all announce at once.
    private var launchDate = Date()

    private var settingWatch: AnyCancellable?

    private override init() {
        super.init()
    }

    /// Follows the "Bluetooth audio connections" setting. Call once the notch is on screen:
    /// the first registration waits for macOS's Bluetooth permission prompt to be answered.
    func follow() {
        guard settingWatch == nil else { return }
        settingWatch = Defaults.publisher(.showBudsConnected).map(\.newValue).removeDuplicates()
            .sink { [weak self] on in
                MainActor.assumeIsolated { on ? self?.start() : self?.stop() }
            }
    }

    func start() {
        guard connectNotification == nil else { return }
        // Refused: registering could wait on Bluetooth for nothing
        guard ![.denied, .restricted].contains(CBManager.authorization) else { return }
        launchDate = Date()
        connectNotification = IOBluetoothDevice.register(
            forConnectNotifications: self,
            selector: #selector(deviceConnected(_:device:))
        )
    }

    func stop() {
        connectNotification?.unregister()
        connectNotification = nil
    }

    @objc nonisolated private func deviceConnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        guard device.deviceClassMajor == BluetoothDeviceClassMajor(kBluetoothDeviceClassMajorAudio) else { return }
        let name = device.name ?? "Bluetooth audio"
        Task { @MainActor in
            self.announce(name)
        }
    }

    private func announce(_ name: String) {
        // IOBluetooth replays existing connections right after registering
        guard Date().timeIntervalSince(launchDate) > 2, Defaults[.showBudsConnected] else { return }
        recentConnection = Connection(name: name, date: Date())
        clearTask?.cancel()
        clearTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(self?.displayDuration ?? 4))
            guard !Task.isCancelled else { return }
            self?.recentConnection = nil
        }
    }
}
