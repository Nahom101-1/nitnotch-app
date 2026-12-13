//
//  BatteryStatusViewModel.swift
//  NitNotch
//
//  The battery, as the notch shows it. macOS calls back whenever a power source changes
//  (level, charger, charging), and posts a notification when Low Power Mode changes;
//  nothing polls. Plugging in, unplugging and Low Power Mode briefly show the battery in
//  the notch; crossing 20 % / 10 % or reaching 100 % raises an alert.
//

import AppKit
import Defaults
import IOKit.ps
import SwiftUI

@MainActor
final class BatteryStatusViewModel: ObservableObject {
    static let shared = BatteryStatusViewModel()

    /// Percent, 0…100.
    @Published private(set) var levelBattery: Float = 0
    @Published private(set) var maxCapacity: Float = 100
    @Published private(set) var isPluggedIn = false
    @Published private(set) var isCharging = false
    @Published private(set) var isInLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
    /// Minutes, when macOS has an estimate.
    @Published private(set) var timeToFullCharge = 0

    private var alertsArmed = AlertsArmed()
    private var source: CFRunLoopSource?

    private init() {
        update(announce: false)
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let model = Unmanaged<BatteryStatusViewModel>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { model.update(announce: true) }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            self.source = source
        }
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil,
                                               queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isInLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
                self.showInNotch()
            }
        }
    }

    /// The internal battery's state, or nil on a Mac without one.
    struct Reading: Equatable {
        var level: Float
        var maxCapacity: Float
        var pluggedIn: Bool
        var charging: Bool
        var minutesToFull: Int
    }

    nonisolated static func read() -> Reading? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            return reading(from: d)
        }
        return nil
    }

    /// One power source description (IOKit's keys) as a reading.
    nonisolated static func reading(from d: [String: Any]) -> Reading? {
        guard let current = (d[kIOPSCurrentCapacityKey] as? NSNumber)?.floatValue else { return nil }
        let max = (d[kIOPSMaxCapacityKey] as? NSNumber)?.floatValue ?? 100
        // Capacity is usually already a percentage; older Macs report raw mAh
        let level = max > 0 && max != 100 ? current / max * 100 : current
        return Reading(level: min(level, 100), maxCapacity: max,
                       pluggedIn: d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue,
                       charging: d[kIOPSIsChargingKey] as? Bool ?? false,
                       minutesToFull: Swift.max((d[kIOPSTimeToFullChargeKey] as? Int) ?? 0, 0))
    }

    private func update(announce: Bool) {
        guard let r = Self.read() else { return }
        let previous = levelBattery
        let plugChanged = r.pluggedIn != isPluggedIn
        let chargingChanged = r.charging != isCharging
        withAnimation {
            levelBattery = r.level
            maxCapacity = r.maxCapacity
            isPluggedIn = r.pluggedIn
            isCharging = r.charging
            timeToFullCharge = r.minutesToFull
        }
        guard announce else { return }
        if plugChanged || chargingChanged { showInNotch() }
        if let alert = Self.levelAlert(from: previous, to: r.level, pluggedIn: r.pluggedIn, armed: &alertsArmed),
           Defaults[.showPowerStatusNotifications] {
            Self.announce(alert)
        }
    }

    private func showInNotch() {
        NotchCoordinator.shared.toggleExpandingView(status: true, type: .battery)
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
