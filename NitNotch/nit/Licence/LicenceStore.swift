//
//  LicenceStore.swift
//  NitNotch
//
//  The 3-day trial and the yearly licence. Builds made without a Polar organisation ID
//  (development builds and forks) are always unlocked. The state lives in preferences,
//  not the Keychain: ad-hoc signed updates would otherwise ask for Keychain access
//  after every update, and the source is public anyway.
//

import AppKit
import Foundation
import os

enum LicenceState: Equatable {
    /// No licensing in this build.
    case unlocked
    case trial(daysLeft: Int)
    case licensed
    case expired(ExpiredReason)

    enum ExpiredReason: Equatable {
        case trialOver, subscriptionEnded
        /// A valid key that hasn't been confirmed for longer than the offline grace.
        case checkOverdue
    }
}

@MainActor
final class LicenceStore: ObservableObject {
    struct Config {
        var organizationID = ""
        var apiBase: URL?
        var checkoutURL: URL?
        var portalURL: URL?
        var price = "$4.99 a year"

        var isConfigured: Bool { !organizationID.isEmpty }

        static var fromBundle: Config {
            func value(_ key: String) -> String {
                (Bundle.main.object(forInfoDictionaryKey: key) as? String)?
                    .trimmingCharacters(in: .whitespaces) ?? ""
            }
            func url(_ key: String) -> URL? { value(key).isEmpty ? nil : URL(string: value(key)) }
            return Config(organizationID: value("NitPolarOrganizationID"), apiBase: url("NitPolarAPIBase"),
                          checkoutURL: url("NitCheckoutURL"), portalURL: url("NitCustomerPortalURL"))
        }
    }

    nonisolated static let trialDays = 3
    /// How long a licence keeps working offline after the last successful check.
    nonisolated static let offlineGrace: TimeInterval = 14 * 86_400
    private static let checkInterval: TimeInterval = 86_400
    private static let log = Logger(subsystem: "com.nahom101.nitnotch", category: "Licence")

    static let shared: LicenceStore = {
        let config = Config.fromBundle
        var client = PolarClient(organizationID: config.organizationID)
        if let base = config.apiBase { client.baseURL = base }
        return LicenceStore(config: config, api: client, defaults: .standard, now: Date.init)
    }()

    @Published private(set) var state: LicenceState = .unlocked
    @Published private(set) var isWorking = false
    @Published private(set) var lastError: String?

    let config: Config
    private let api: LicenceAPI
    private let defaults: UserDefaults
    private let now: () -> Date
    private var ticker: Task<Void, Never>?

    init(config: Config, api: LicenceAPI, defaults: UserDefaults, now: @escaping () -> Date) {
        self.config = config
        self.api = api
        self.defaults = defaults
        self.now = now
        recompute()
    }

    /// The notch is locked once the trial is over and there's no valid licence.
    var isLocked: Bool {
        if case .expired = state { return true }
        return false
    }

    var hasKey: Bool { key != nil }

    /// The key with only its last characters visible, for Settings.
    var maskedKey: String? {
        key.map { "••••" + $0.suffix(6) }
    }

    func start() {
        guard config.isConfigured else { return }
        if firstLaunch == nil { firstLaunch = now() }
        recompute()
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshIfDue()
                try? await Task.sleep(for: .seconds(3600))
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.refreshIfDue() }
        }
    }

    // MARK: - Actions

    @discardableResult
    func activate(_ rawKey: String) async -> Bool {
        let newKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newKey.isEmpty, config.isConfigured else { return false }
        isWorking = true
        defer { isWorking = false }
        do {
            let activation = try await api.activate(key: newKey, label: Self.machineLabel)
            key = newKey
            activationID = activation
            lastGood = now()
            revoked = false
            lastError = nil
            recompute()
            return true
        } catch {
            lastError = Self.message(for: error as? LicenceError ?? .unavailable)
            return false
        }
    }

    /// Frees this Mac's activation so the key can be used on another one.
    func deactivate() async {
        guard let key, let activationID else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await api.deactivate(key: key, activationID: activationID)
        } catch LicenceError.unavailable {
            lastError = Self.message(for: .unavailable)
            return
        } catch {
            // Already gone on Polar's side; forget it here too
        }
        forgetKey()
    }

    /// Checks the licence with Polar now.
    func refresh() async {
        guard let key, let activationID else { recompute(); return }
        do {
            try await api.validate(key: key, activationID: activationID)
            lastGood = now()
            revoked = false
            lastError = nil
        } catch LicenceError.unavailable {
            // Offline or Polar is down: the grace window covers it
            Self.log.info("Licence check unavailable")
        } catch {
            revoked = true
        }
        lastChecked = now()
        recompute()
    }

    func openCheckout() {
        if let url = config.checkoutURL { NSWorkspace.shared.open(url) }
    }

    func openPortal() {
        if let url = config.portalURL { NSWorkspace.shared.open(url) }
    }

    private func refreshIfDue() async {
        recompute()
        guard hasKey else { return }
        if let lastChecked, now().timeIntervalSince(lastChecked) < Self.checkInterval { return }
        await refresh()
    }

    private func forgetKey() {
        key = nil
        activationID = nil
        lastGood = nil
        revoked = false
        recompute()
    }

    private func recompute() {
        let next = Self.resolve(configured: config.isConfigured, now: now(), firstLaunch: firstLaunch,
                                hasKey: hasKey, lastGood: lastGood, revoked: revoked)
        if next != state { state = next }
    }

    // MARK: - Rules

    nonisolated static func resolve(configured: Bool, now: Date, firstLaunch: Date?, hasKey: Bool,
                                    lastGood: Date?, revoked: Bool) -> LicenceState {
        guard configured else { return .unlocked }
        if hasKey, !revoked, let lastGood, now.timeIntervalSince(lastGood) < offlineGrace {
            return .licensed
        }
        let start = firstLaunch ?? now
        let remaining = start.addingTimeInterval(TimeInterval(trialDays) * 86_400).timeIntervalSince(now)
        if remaining > 0 { return .trial(daysLeft: Int((remaining / 86_400).rounded(.up))) }
        guard hasKey else { return .expired(.trialOver) }
        return .expired(revoked ? .subscriptionEnded : .checkOverdue)
    }

    nonisolated static func message(for error: LicenceError) -> String {
        switch error {
        case .notFound: "That key wasn't found, or its subscription has ended."
        case .notPermitted: "That key is already in use on its maximum number of Macs. Deactivate one first."
        case .unavailable: "Couldn't reach the licence server. Check your connection and try again."
        }
    }

    /// The Mac's model identifier (e.g. Mac15,6): tells activations apart without naming anyone.
    nonisolated static var machineLabel: String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var model = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.model", &model, &size, nil, 0)
        let name = String(cString: model)
        return name.isEmpty ? "Mac" : name
    }

    // MARK: - Storage

    private var firstLaunch: Date? {
        get { defaults.object(forKey: "licenceFirstLaunch") as? Date }
        set { defaults.set(newValue, forKey: "licenceFirstLaunch") }
    }
    private var key: String? {
        get { defaults.string(forKey: "licenceKey") }
        set { defaults.set(newValue, forKey: "licenceKey") }
    }
    private var activationID: String? {
        get { defaults.string(forKey: "licenceActivationID") }
        set { defaults.set(newValue, forKey: "licenceActivationID") }
    }
    private var lastGood: Date? {
        get { defaults.object(forKey: "licenceLastGood") as? Date }
        set { defaults.set(newValue, forKey: "licenceLastGood") }
    }
    private var lastChecked: Date? {
        get { defaults.object(forKey: "licenceLastChecked") as? Date }
        set { defaults.set(newValue, forKey: "licenceLastChecked") }
    }
    private var revoked: Bool {
        get { defaults.bool(forKey: "licenceRevoked") }
        set { defaults.set(newValue, forKey: "licenceRevoked") }
    }
}
