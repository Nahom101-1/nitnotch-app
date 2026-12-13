//
//  ScriptedPlayerSource.swift
//  NitNotch
//
//  Follows Spotify or Apple Music through AppleScript. Nothing polls: each app posts a
//  distributed notification on every play, pause and track change, and NitNotch reads the
//  state then (and when asked, e.g. as the notch opens).
//

import AppKit
import Combine

/// Runs AppleScript off the main thread, one script at a time (NSAppleScript isn't
/// thread-safe), compiling each distinct script once.
enum AppleScriptRunner {
    private static let queue = DispatchQueue(label: "com.nahom101.nitnotch.applescript", qos: .userInitiated)
    nonisolated(unsafe) private static var compiled: [String: NSAppleScript] = [:]

    /// The script's result, or nil if it failed to compile or run.
    static func run(_ source: String) async -> NSAppleEventDescriptor? {
        await withCheckedContinuation { continuation in
            queue.async {
                let script: NSAppleScript?
                if let cached = compiled[source] {
                    script = cached
                } else {
                    script = NSAppleScript(source: source)
                    if script?.compileAndReturnError(nil) == true { compiled[source] = script }
                }
                var error: NSDictionary?
                let result = script?.executeAndReturnError(&error)
                continuation.resume(returning: error == nil ? result : nil)
            }
        }
    }
}

@MainActor
final class ScriptedPlayerSource: MusicSource {
    let player: ScriptedPlayer
    private let subject = PassthroughSubject<PlayerSnapshot, Never>()
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var refreshing: Task<Void, Never>?

    init(player: ScriptedPlayer) {
        self.player = player
    }

    var snapshots: AnyPublisher<PlayerSnapshot, Never> { subject.eraseToAnyPublisher() }
    var capabilities: PlayerCapabilities { player.capabilities }

    var isPlayerRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: player.bundleID).isEmpty
    }

    func start() {
        guard observers.isEmpty else { return }
        let distributed = DistributedNotificationCenter.default()
        observers.append((distributed, distributed.addObserver(forName: .init(player.notification), object: nil,
                                                                queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleRefresh() }
        }))
        // Quitting posts nothing to read: report it stopped
        let workspace = NSWorkspace.shared.notificationCenter
        observers.append((workspace, workspace.addObserver(forName: NSWorkspace.didTerminateApplicationNotification,
                                                           object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                guard let self, app?.bundleIdentifier == self.player.bundleID else { return }
                self.subject.send(PlayerSnapshot(bundleID: self.player.bundleID))
            }
        }))
        scheduleRefresh()
    }

    func stop() {
        for (center, observer) in observers { center.removeObserver(observer) }
        observers = []
        refreshing?.cancel()
    }

    /// Notifications can come in bursts (a skip posts several); read once for each burst.
    private func scheduleRefresh() {
        refreshing?.cancel()
        refreshing = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(20))
            guard !Task.isCancelled else { return }
            await self?.refresh()
        }
    }

    func refresh() async {
        guard isPlayerRunning, let reply = await AppleScriptRunner.run(player.stateScript) else { return }
        // An empty reply means the app is open with nothing loaded
        subject.send(player.parse(reply) ?? PlayerSnapshot(bundleID: player.bundleID))
    }

    func perform(_ command: PlayerCommand) async {
        guard isPlayerRunning, let script = player.commandScript(command) else { return }
        _ = await AppleScriptRunner.run(script)
        try? await Task.sleep(for: player.settleTime)
        await refresh()
    }
}
