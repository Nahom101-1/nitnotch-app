//
//  FocusTimerManager.swift
//  NitNotch
//
//  A single focus timer shown as a closing ring in the closed notch.
//

import AppKit
import Combine
import Defaults

@MainActor
final class FocusTimerManager: ObservableObject {
    static let shared = FocusTimerManager()

    @Published private(set) var endDate: Date?
    @Published private(set) var duration: TimeInterval = 0
    /// Remaining time frozen while paused.
    @Published private(set) var pausedRemaining: TimeInterval?
    /// True for a few seconds after a timer completes, so the glyph can show "done".
    @Published private(set) var justFinished = false

    private var finishTask: Task<Void, Never>?

    private init() {}

    var isActive: Bool { endDate != nil || pausedRemaining != nil }
    var isPaused: Bool { pausedRemaining != nil }

    func remaining(at date: Date = Date()) -> TimeInterval {
        if let pausedRemaining { return pausedRemaining }
        guard let endDate else { return 0 }
        return max(endDate.timeIntervalSince(date), 0)
    }

    /// Fraction of the ring still open, 1 → 0.
    func progressRemaining(at date: Date = Date()) -> Double {
        duration > 0 ? remaining(at: date) / duration : 0
    }

    func start(minutes: Int? = nil) {
        let length = TimeInterval((minutes ?? Defaults[.focusTimerMinutes]) * 60)
        duration = length
        pausedRemaining = nil
        justFinished = false
        schedule(endDate: Date().addingTimeInterval(length))
    }

    func togglePause() {
        if let pausedRemaining {
            self.pausedRemaining = nil
            schedule(endDate: Date().addingTimeInterval(pausedRemaining))
        } else if endDate != nil {
            pausedRemaining = remaining()
            endDate = nil
            finishTask?.cancel()
        }
    }

    func stop() {
        finishTask?.cancel()
        endDate = nil
        pausedRemaining = nil
        duration = 0
    }

    private func schedule(endDate: Date) {
        self.endDate = endDate
        finishTask?.cancel()
        finishTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(endDate.timeIntervalSinceNow, 0)))
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    private func finish() {
        let minutes = Int((duration / 60).rounded())
        stop()
        NSSound(named: "Glass")?.play()
        PingCenter.shared.post(title: "Focus done", detail: minutes > 0 ? "\(minutes) minutes" : nil, status: .ok)
        justFinished = true
        finishTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.justFinished = false
        }
    }
}
