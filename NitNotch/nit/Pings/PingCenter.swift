//
//  PingCenter.swift
//  NitNotch
//
//  The notch's attention queue. "Done" pings from the terminal, agents and CI arrive
//  through nitnotch://ping?title=…&status=ok|fail|info&detail=…; NitNotch posts its own
//  too (a finished focus timer, a failed share). One at a time, rate-limited.
//
//  Outcomes (ok, fail) are worth a moment of attention: the notch grows a row to say what
//  happened. Notes (info) stay a quiet glyph, and so does everything during a call.
//

import AppKit
import Combine
import Defaults
import Foundation
import SwiftUI

struct Ping: Identifiable, Equatable {
    enum Status: String {
        case ok, fail, info

        var color: Color {
            switch self {
            case .ok: return NitTheme.mint
            case .fail: return NitTheme.coral
            case .info: return NitTheme.sky
            }
        }

        /// The short word in the glyph when the full message is in the attention row.
        var label: String {
            switch self {
            case .ok: return "Done"
            case .fail: return "Failed"
            case .info: return "Note"
            }
        }
    }

    let id = UUID()
    let title: String
    let detail: String?
    let status: Status
    let date: Date
    /// Shown with an attention row under the glyph, not just in it.
    var prominent = false
    /// Clicking the notch while this shows brings this app forward (a terminal, an editor).
    var activate: String?
    /// Opened on click instead, e.g. a CI run's web page.
    var link: URL?
    var duration: TimeInterval = 6
    /// Pings with a tag replace each other and can be dismissed when they no longer apply.
    var tag: String?
    /// The short word in the glyph, when the status word doesn't fit ("You're up").
    var badge: String?
    /// A video call: clicking opens the pre-call check (mirror, light, Join) instead.
    var callCheck = false

    var isActionable: Bool { activate != nil || link != nil }

    /// Outcomes get attention; notes don't, and nothing does while the microphone is busy.
    static func isProminent(_ status: Status, inCall: Bool) -> Bool {
        status != .info && !inCall
    }
}

@MainActor
final class PingCenter: ObservableObject {
    static let shared = PingCenter()

    /// The ping currently shown in the notch.
    @Published private(set) var current: Ping?
    /// Most recent pings, newest first.
    @Published private(set) var recent: [Ping] = []

    private var queue: [Ping] = []
    private var displayTask: Task<Void, Never>?
    private var receivedDates: [Date] = []

    private let displayDuration: TimeInterval = 6
    private let maxTitleLength = 60
    private let maxDetailLength = 80
    /// Any process can open a nitnotch:// URL, so cap how fast pings can arrive.
    private let rateLimit = (count: 5, window: TimeInterval(10))

    private init() {}

    /// Handles nitnotch:// URLs. Returns false for URLs this center doesn't own.
    @discardableResult
    func handle(url: URL) -> Bool {
        guard url.scheme?.lowercased() == "nitnotch", url.host?.lowercased() == "ping" else { return false }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first { $0.name == name }?.value?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let title = value("title").flatMap { $0.isEmpty ? nil : $0 } ?? "Done"
        post(title: title, detail: value("detail"), status: Ping.Status(rawValue: value("status") ?? "") ?? .info)
        return true
    }

    func post(title: String, detail: String?, status: Ping.Status, prominent: Bool? = nil,
              activate: String? = nil, link: URL? = nil, duration: TimeInterval? = nil, tag: String? = nil,
              badge: String? = nil, callCheck: Bool = false) {
        let now = Date()
        // A newer word on something already showing or waiting isn't more traffic: no limit
        let replaces = tag.map { tag in current?.tag == tag || queue.contains { $0.tag == tag } } ?? false
        if !replaces {
            receivedDates = receivedDates.filter { now.timeIntervalSince($0) < rateLimit.window }
            guard receivedDates.count < rateLimit.count else { return }
            receivedDates.append(now)
        }

        let inCall = Defaults[.quietDuringCalls] && CallDetector.isMicrophoneInUse
        let ping = Ping(
            title: String(title.prefix(maxTitleLength)),
            detail: detail.flatMap { $0.isEmpty ? nil : String($0.prefix(maxDetailLength)) },
            status: status,
            date: now,
            prominent: (prominent ?? Ping.isProminent(status, inCall: false)) && !inCall,
            activate: activate,
            link: link,
            duration: duration ?? displayDuration,
            tag: tag,
            badge: badge,
            callCheck: callCheck
        )
        recent.insert(ping, at: 0)
        recent = Array(recent.prefix(20))
        if let tag {
            queue.removeAll { $0.tag == tag }
            if current?.tag == tag {
                show(ping)
                return
            }
        }
        queue.append(ping)
        if current == nil {
            showNextIfIdle()
        } else {
            yieldIfLong()
        }
    }

    /// Clears a tagged ping (shown or queued) that no longer applies.
    func dismiss(tag: String) {
        queue.removeAll { $0.tag == tag }
        if current?.tag == tag { hideCurrent() }
    }

    /// Clears pings that point at an app the user just went to: they're already there.
    func dismiss(activating bundleID: String) {
        queue.removeAll { $0.activate == bundleID }
        if current?.activate == bundleID { hideCurrent() }
    }

    /// The click on an actionable ping: bring its app forward or open its link.
    func performAction() -> Bool {
        guard let ping = current, ping.isActionable else { return false }
        if ping.callCheck, let link = ping.link, CallCheck.shared.wanted {
            CallCheck.shared.begin(title: ping.title, detail: ping.detail, url: link)
            if let tag = ping.tag { queue.removeAll { $0.tag == tag } }
            hideCurrent()
            // Not handled here: the notch opens, into the check
            return false
        }
        if let id = ping.activate, let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first {
            app.activate()
        } else if let link = ping.link {
            NSWorkspace.shared.open(link)
            if ping.tag?.hasPrefix("event-") == true { Metrics.shared.count(.meetingsJoined) }
        }
        if let tag = ping.tag { queue.removeAll { $0.tag == tag } }
        hideCurrent()
        return true
    }

    // MARK: - Showing

    /// When the shown ping ends.
    private var currentEnds: Date?
    /// How long a long ping (a meeting heads-up, an agent waiting) keeps the notch once
    /// something else is waiting; it comes back afterwards for the rest of its time.
    private let yieldAfter: TimeInterval = 4

    private var activationObserver: NSObjectProtocol?

    private func show(_ ping: Ping) {
        displayTask?.cancel()
        withAnimation(NitTheme.openSpring) { current = ping }
        currentEnds = Date().addingTimeInterval(ping.duration)
        observeActivations()
        schedule(after: ping.duration)
        if !queue.isEmpty { yieldIfLong() }
    }

    private func schedule(after seconds: TimeInterval, requeueRest: Bool = false) {
        displayTask?.cancel()
        displayTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            self.endCurrent(requeueRest: requeueRest)
        }
    }

    /// Something is waiting behind a long ping: let it go first, then bring the long one back.
    private func yieldIfLong() {
        guard let ends = currentEnds, ends.timeIntervalSinceNow > yieldAfter + 4 else { return }
        schedule(after: yieldAfter, requeueRest: true)
    }

    private func endCurrent(requeueRest: Bool) {
        if requeueRest, var rest = current, let ends = currentEnds, ends.timeIntervalSinceNow > 4 {
            rest.duration = ends.timeIntervalSinceNow
            queue.append(rest)
        }
        hideCurrent()
    }

    private func hideCurrent() {
        displayTask?.cancel()
        withAnimation(NitTheme.openSpring) { current = nil }
        currentEnds = nil
        displayTask = Task { [weak self] in
            // Brief gap so consecutive pings read as separate events
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            self?.showNextIfIdle()
        }
    }

    private func showNextIfIdle() {
        guard current == nil, !queue.isEmpty else { return }
        show(queue.removeFirst())
    }

    private func observeActivations() {
        guard activationObserver == nil else { return }
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let id = app?.bundleIdentifier else { return }
            MainActor.assumeIsolated { self?.dismiss(activating: id) }
        }
    }
}
