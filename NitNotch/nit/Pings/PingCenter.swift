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

    func post(title: String, detail: String?, status: Ping.Status) {
        let now = Date()
        receivedDates = receivedDates.filter { now.timeIntervalSince($0) < rateLimit.window }
        guard receivedDates.count < rateLimit.count else { return }
        receivedDates.append(now)

        let inCall = Defaults[.quietDuringCalls] && CallDetector.isMicrophoneInUse
        let ping = Ping(
            title: String(title.prefix(maxTitleLength)),
            detail: detail.flatMap { $0.isEmpty ? nil : String($0.prefix(maxDetailLength)) },
            status: status,
            date: now,
            prominent: Ping.isProminent(status, inCall: inCall)
        )
        recent.insert(ping, at: 0)
        recent = Array(recent.prefix(20))
        queue.append(ping)
        showNextIfIdle()
    }

    private func showNextIfIdle() {
        guard current == nil, !queue.isEmpty else { return }
        let ping = queue.removeFirst()
        withAnimation(NitTheme.openSpring) { current = ping }
        displayTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(self?.displayDuration ?? 6))
            guard !Task.isCancelled, let self else { return }
            withAnimation(NitTheme.openSpring) { self.current = nil }
            // Brief gap so consecutive pings read as separate events
            try? await Task.sleep(for: .milliseconds(250))
            self.showNextIfIdle()
        }
    }
}
