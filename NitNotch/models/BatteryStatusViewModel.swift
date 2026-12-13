import Cocoa
import Defaults
import Foundation
import IOKit.ps
import SwiftUI

/// A view model that manages and monitors the battery status of the device
class BatteryStatusViewModel: ObservableObject {

    private var wasCharging: Bool = false
    private var powerSourceChangedCallback: IOPowerSourceCallbackType?
    private var runLoopSource: Unmanaged<CFRunLoopSource>?

    @ObservedObject var coordinator = NotchCoordinator.shared

    @Published private(set) var levelBattery: Float = 0.0
    @Published private(set) var maxCapacity: Float = 0.0
    @Published private(set) var isPluggedIn: Bool = false
    @Published private(set) var isCharging: Bool = false
    @Published private(set) var isInLowPowerMode: Bool = false
    @Published private(set) var isInitial: Bool = false
    @Published private(set) var timeToFullCharge: Int = 0
    @Published private(set) var statusText: String = ""
    private var alertsArmed = AlertsArmed()

    private let managerBattery = BatteryActivityManager.shared
    private var managerBatteryId: Int?

    static let shared = BatteryStatusViewModel()

    /// Initializes the view model with a given NotchViewModel instance
    /// - Parameter vm: The NotchViewModel instance
    private init() {
        setupPowerStatus()
        setupMonitor()
    }

    /// Sets up the initial power status by fetching battery information
    private func setupPowerStatus() {
        let batteryInfo = managerBattery.initializeBatteryInfo()
        updateBatteryInfo(batteryInfo)
    }

    /// Sets up the monitor to observe battery events
    private func setupMonitor() {
        managerBatteryId = managerBattery.addObserver { [weak self] event in
            guard let self = self else { return }
            self.handleBatteryEvent(event)
        }
    }

    /// Handles battery events and updates the corresponding properties
    /// - Parameter event: The battery event to handle
    private func handleBatteryEvent(_ event: BatteryActivityManager.BatteryEvent) {
        switch event {
        case .powerSourceChanged(let isPluggedIn):
            print("🔌 Power source: \(isPluggedIn ? "Connected" : "Disconnected")")
            withAnimation {
                self.isPluggedIn = isPluggedIn
                self.statusText = isPluggedIn ? "Plugged In" : "Unplugged"
                self.notifyImportanChangeStatus()
            }

        case .batteryLevelChanged(let level):
            let previous = self.levelBattery
            withAnimation {
                self.levelBattery = level
            }
            if let alert = Self.levelAlert(from: previous, to: level, pluggedIn: self.isPluggedIn, armed: &self.alertsArmed),
               Defaults[.showPowerStatusNotifications] {
                Self.announce(alert)
            }

        case .lowPowerModeChanged(let isEnabled):
            print("⚡ Low power mode: \(isEnabled ? "Enabled" : "Disabled")")
            self.notifyImportanChangeStatus()
            withAnimation {
                self.isInLowPowerMode = isEnabled
                self.statusText = "Low Power: \(self.isInLowPowerMode ? "On" : "Off")"
            }

        case .isChargingChanged(let isCharging):
            print("🔌 Charging: \(isCharging ? "Yes" : "No")")
            print("maxCapacity: \(self.maxCapacity)")
            print("levelBattery: \(self.levelBattery)")
            self.notifyImportanChangeStatus()
            withAnimation {
                self.isCharging = isCharging
                self.statusText =
                    isCharging
                    ? "Charging battery"
                    : (self.levelBattery < self.maxCapacity ? "Not charging" : "Full charge")
            }

        case .timeToFullChargeChanged(let time):
            print("🕒 Time to full charge: \(time) minutes")
            withAnimation {
                self.timeToFullCharge = time
            }

        case .maxCapacityChanged(let capacity):
            print("🔋 Max capacity: \(capacity)")
            withAnimation {
                self.maxCapacity = capacity
            }

        case .error(let description):
            print("⚠️ Error: \(description)")
        }
    }

    /// Updates the battery information with the given BatteryInfo instance
    /// - Parameter batteryInfo: The BatteryInfo instance containing the battery data
    private func updateBatteryInfo(_ batteryInfo: BatteryInfo) {
        withAnimation {
            self.levelBattery = batteryInfo.currentCapacity
            self.isPluggedIn = batteryInfo.isPluggedIn
            self.isCharging = batteryInfo.isCharging
            self.isInLowPowerMode = batteryInfo.isInLowPowerMode
            self.timeToFullCharge = batteryInfo.timeToFullCharge
            self.maxCapacity = batteryInfo.maxCapacity
            self.statusText = batteryInfo.isPluggedIn ? "Plugged In" : "Unplugged"
        }
    }

    /// Notifies important changes in the battery status with an optional delay
    /// - Parameter delay: The delay before notifying the change, default is 0.0
    private func notifyImportanChangeStatus(delay: Double = 0.0) {
        Task {
            try? await Task.sleep(for: .seconds(delay))
            self.coordinator.toggleExpandingView(status: true, type: .battery)
        }
    }

    deinit {
        print("🔌 Cleaning up battery monitoring...")
        if let managerBatteryId: Int = managerBatteryId {
            managerBattery.removeObserver(byId: managerBatteryId)
        }
    }

}

// MARK: - Low and full

enum BatteryLevelAlert: Equatable {
    case low(Int)
    case full
}

extension BatteryStatusViewModel {
    /// Which alerts may fire. Each disarms when it fires and re-arms only once the level has
    /// really moved away, so a battery hovering at 99-100 % or 20 % doesn't repeat itself.
    struct AlertsArmed: Equatable {
        var full = true
        var low: Set<Int> = [10, 20]
    }

    /// Crossing 20 % or 10 % on battery, or reaching 100 % while plugged in.
    nonisolated static func levelAlert(from previous: Float, to current: Float, pluggedIn: Bool,
                                       armed: inout AlertsArmed) -> BatteryLevelAlert? {
        // Re-arm: full after unplugging or dropping below 95 %; low after climbing 5 points above it
        if !pluggedIn || current < 95 { armed.full = true }
        for threshold in [10, 20] where current >= Float(threshold + 5) { armed.low.insert(threshold) }
        // The first reading after launch starts from 0; that's not a crossing
        guard previous > 0 else { return nil }
        if !pluggedIn {
            for threshold in [10, 20] where armed.low.contains(threshold)
                && previous > Float(threshold) && current <= Float(threshold) {
                armed.low.remove(threshold)
                return .low(threshold)
            }
            return nil
        }
        guard armed.full, previous < 100, current >= 100 else { return nil }
        armed.full = false
        return .full
    }

    @MainActor
    static func announce(_ alert: BatteryLevelAlert) {
        switch alert {
        case .low(let threshold):
            PingCenter.shared.post(title: "Battery low", detail: "\(threshold)% left", status: .fail, prominent: true,
                                   duration: 8, tag: "battery", badge: "\(threshold)%")
        case .full:
            PingCenter.shared.post(title: "Fully charged", detail: "You can unplug", status: .ok, prominent: true,
                                   duration: 6, tag: "battery", badge: "100%")
        }
    }
}
