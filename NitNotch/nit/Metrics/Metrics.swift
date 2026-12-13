//
//  Metrics.swift
//  NitNotch
//
//  Anonymous usage data, only when the user turns it on. A fixed list of signals: one
//  at launch, one summary of yesterday's counts, crashes and failures by category. Never
//  song titles, file names, clipboard content or calendar events. Builds without an app ID
//  (development builds and forks) send nothing at all.
//

import AppKit
import Defaults
import MetricKit
import os
import TelemetryDeck

/// Things worth counting to learn which parts of the notch get used.
enum UsageCounter: String, CaseIterable {
    case notchOpens, peeks, tabHome, tabShelf, tabCalendar, tabClips
    case shelfDrops, screenshotsHeld, downloadsHeld, clipsRecopied, timersStarted, meetingsJoined, selfiesTaken
    case agentAlerts, terminalAlerts, ciAlerts, unreadAlerts
}

/// One day's counts, kept until the next day starts and they're sent as a summary.
struct UsageDay: Codable, Equatable, Defaults.Serializable {
    var day: String
    var counts: [String: Int] = [:]
}

protocol MetricSink {
    func signal(_ name: String, parameters: [String: String])
}

private struct TelemetryDeckSink: MetricSink {
    func signal(_ name: String, parameters: [String: String]) {
        TelemetryDeck.signal(name, parameters: parameters)
    }
}

extension Defaults.Keys {
    /// Send anonymous usage data. Off until the user turns it on in onboarding or About.
    static let shareUsage = Key<Bool>("shareUsage", default: false)
    static let usageDay = Key<UsageDay?>("usageDay", default: nil)
}

@MainActor
final class Metrics: NSObject {
    static let shared = Metrics(
        appID: Bundle.main.object(forInfoDictionaryKey: "NitTelemetryAppID") as? String,
        sink: nil
    )

    private static let log = Logger(subsystem: "com.nahom101.nitnotch", category: "Metrics")

    private let appID: String
    private var sink: MetricSink?
    private let injectedSink: MetricSink?
    private var observation: Defaults.Observation?

    /// `sink` is for tests; the app passes nil and gets TelemetryDeck once sharing is on.
    init(appID: String?, sink: MetricSink?) {
        self.appID = appID?.trimmingCharacters(in: .whitespaces) ?? ""
        injectedSink = sink
        super.init()
    }

    /// True when signals actually leave the Mac.
    var isSending: Bool { sink != nil }

    /// Whether this build can send at all (an app ID was set when it was built).
    var isAvailable: Bool { !appID.isEmpty || injectedSink != nil }

    func start() {
        observation = Defaults.observe(.shareUsage) { [weak self] change in
            Task { @MainActor in self?.setEnabled(change.newValue) }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
    }

    private func setEnabled(_ on: Bool) {
        guard on, isAvailable else {
            if sink != nil, injectedSink == nil { TelemetryDeck.terminate() }
            sink = nil
            Defaults[.usageDay] = nil
            MXMetricManager.shared.remove(self)
            return
        }
        guard sink == nil else { return }
        if let injectedSink {
            sink = injectedSink
        } else {
            let config = TelemetryDeck.Config(appID: appID)
            // Only the signals below; no automatic session signals
            config.sendNewSessionBeganSignal = false
            config.sessionStatsEnabled = false
            TelemetryDeck.initialize(config: config)
            sink = TelemetryDeckSink()
            MXMetricManager.shared.add(self)
        }
        send("launched", configSnapshot())
        rollOver()
    }

    @objc private func didWake() { rollOver() }

    // MARK: - Counting

    func count(_ counter: UsageCounter, now: Date = Date()) {
        guard isSending else { return }
        rollOver(now: now)
        Defaults[.usageDay] = Self.adding(counter, to: Defaults[.usageDay], now: now)
    }

    /// Sends the stored day as a summary once a new day has started.
    func rollOver(now: Date = Date()) {
        guard isSending, let finished = Self.finishedDay(Defaults[.usageDay], now: now) else { return }
        send("dailySummary", configSnapshot().merging(Self.summary(of: finished)) { $1 })
        Defaults[.usageDay] = UsageDay(day: Self.dayString(now))
    }

    nonisolated static func adding(_ counter: UsageCounter, to day: UsageDay?, now: Date) -> UsageDay {
        var day = day ?? UsageDay(day: dayString(now))
        day.counts[counter.rawValue, default: 0] += 1
        return day
    }

    /// The stored day, if it is over and due to be sent.
    nonisolated static func finishedDay(_ day: UsageDay?, now: Date) -> UsageDay? {
        guard let day, day.day != dayString(now) else { return nil }
        return day
    }

    /// Every counter, zero included, so a quiet day still says what wasn't used.
    nonisolated static func summary(of day: UsageDay) -> [String: String] {
        Dictionary(uniqueKeysWithValues: UsageCounter.allCases.map {
            ($0.rawValue, String(day.counts[$0.rawValue] ?? 0))
        })
    }

    // MARK: - One-off signals

    func onboardingFinished() { send("onboardingFinished", configSnapshot()) }

    /// A failure by category only, never the message: `area` is e.g. "spotify", `kind` e.g. "offline".
    func failed(_ area: String, kind: String) { send("failed", ["area": area, "kind": kind]) }

    private func send(_ name: String, _ parameters: [String: String]) {
        guard let sink else { return }
        sink.signal(name, parameters: parameters)
        Self.log.debug("Sent \(name, privacy: .public)")
    }

    // MARK: - Helpers

    /// Which options are in use: enum names and on/off only.
    func configSnapshot() -> [String: String] {
        [
            "playerStyle": Defaults[.playerStyle].rawValue,
            "closedNowPlaying": Defaults[.closedNowPlaying].rawValue,
            "colorMode": Defaults[.colorMode].rawValue,
            "motion": Defaults[.motionIntensity].rawValue,
            "musicSource": Defaults[.mediaController].rawValue,
            "closedLyrics": Defaults[.closedLyrics].rawValue,
            "shelf": String(Defaults[.showShelf]),
            "calendar": String(Defaults[.showCalendar]),
            "hud": String(Defaults[.hudReplacement]),
            "mirror": String(Defaults[.showMirror]),
            "spotifyConnected": String(Defaults[.spotifyConnected]),
            "agentAlerts": String(Defaults[.agentAlerts]),
            "terminalAlerts": String(Defaults[.terminalAlerts]),
            "githubAlerts": String(Defaults[.githubAlerts]),
        ]
    }

    nonisolated static func dayString(_ date: Date) -> String {
        let components = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }
}

extension Metrics: MXMetricManagerSubscriber {
    /// Crash reports from the previous run: the exception type and signal, nothing else.
    nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let crashes = payloads.flatMap { $0.crashDiagnostics ?? [] }.map { crash in
            [
                "exceptionType": crash.exceptionType.map { String($0.intValue) } ?? "none",
                "signal": crash.signal.map { String($0.intValue) } ?? "none",
            ]
        }
        guard !crashes.isEmpty else { return }
        Task { @MainActor in crashes.forEach { self.send("crashed", $0) } }
    }
}

extension NotchViews {
    var usageCounter: UsageCounter {
        switch self {
        case .home: .tabHome
        case .shelf: .tabShelf
        case .calendar: .tabCalendar
        }
    }
}
