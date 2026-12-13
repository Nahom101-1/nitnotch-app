//
//  SystemNowPlayingSource.swift
//  NitNotch
//
//  The system's Now Playing: whatever app is playing (browsers included). macOS 15.4+
//  only lets Apple-signed processes read it, so the bundled mediaremote-adapter (MIT,
//  see THIRD_PARTY_LICENSES) runs under /usr/bin/perl and streams it as JSON lines.
//  Commands go straight to MediaRemote, which any app may send.
//

import AppKit
import Combine

@MainActor
final class SystemNowPlayingSource: MusicSource {
    private let subject = PassthroughSubject<PlayerSnapshot, Never>()
    private var latest = PlayerSnapshot(bundleID: "")
    private let commands = MediaRemoteCommands()
    private var adapter: Process?
    private var stopping = false
    /// Restarts since the adapter last delivered anything; sets the backoff.
    private var restarts = 0
    private var restartTask: Task<Void, Never>?
    private var quitObserver: NSObjectProtocol?

    var snapshots: AnyPublisher<PlayerSnapshot, Never> { subject.eraseToAnyPublisher() }

    /// Volume and favourites aren't part of MediaRemote; Spotify and Music take them by script.
    private var scripted: ScriptedPlayer? {
        [ScriptedPlayer.spotify, .appleMusic].first { $0.bundleID == latest.bundleID }
    }

    var capabilities: PlayerCapabilities { scripted?.capabilities ?? [] }
    var isPlayerRunning: Bool { !latest.bundleID.isEmpty }

    func start() {
        stopping = false
        launch()
        if quitObserver == nil {
            // The adapter would outlive NitNotch otherwise
            quitObserver = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                                                  object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.stop() }
            }
        }
    }

    func stop() {
        stopping = true
        restartTask?.cancel()
        adapter?.terminate()
        adapter = nil
    }

    /// After sleep the adapter may have died while macOS kept the process table entry.
    func ensureRunning() {
        guard !stopping, adapter?.isRunning != true else { return }
        launch()
    }

    // The adapter streams every change; there's nothing to ask for
    func refresh() async {}

    func perform(_ command: PlayerCommand) async {
        switch command {
        case .play: commands.send(.play)
        case .pause: commands.send(.pause)
        case .toggle: commands.send(.toggle)
        case .next: commands.send(.next)
        case .previous: commands.send(.previous)
        case .seek(let time): commands.seek(to: time)
        case .shuffle(let on): commands.shuffle(on)
        case .repeatMode(let mode): commands.repeatMode(mode)
        case .volume, .favorite:
            guard let scripted, let script = scripted.commandScript(command) else { return }
            _ = await AppleScriptRunner.run(script)
            if case .volume(let level) = command {
                latest.volume = level
                subject.send(latest)
            }
        }
    }

    // MARK: - The adapter

    private func launch() {
        guard let script = Bundle.main.url(forResource: "mediaremote-adapter", withExtension: "pl"),
              let framework = Bundle.main.privateFrameworksURL?.appendingPathComponent("MediaRemoteAdapter.framework")
        else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [script.path, framework.path, "stream"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        // Read on the pipe's own queue; decode and publish on the main actor
        nonisolated(unsafe) var splitter = LineSplitter()
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            let messages = splitter.append(chunk).compactMap(NowPlayingDecoder.message(from:))
            guard !messages.isEmpty else { return }
            Task { @MainActor in self?.receive(messages) }
        }
        process.terminationHandler = { [weak self] _ in
            Task { @MainActor in self?.adapterExited() }
        }
        do {
            try process.run()
            adapter = process
        } catch {
            adapterExited()
        }
    }

    private func receive(_ messages: [NowPlayingDecoder.Message]) {
        restarts = 0
        for message in messages {
            latest = NowPlayingDecoder.apply(message, to: latest)
        }
        subject.send(latest)
    }

    /// Restarts after 1, 2, 4 … 30 s; without it the notch would freeze on the last song.
    private func adapterExited() {
        adapter = nil
        guard !stopping else { return }
        let delay = min(pow(2, Double(restarts)), 30)
        restarts += 1
        restartTask?.cancel()
        restartTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.ensureRunning()
        }
    }
}

/// MediaRemote's command functions, looked up once from the private framework.
struct MediaRemoteCommands {
    enum Command: Int {
        case play = 0, pause = 1, toggle = 2, next = 4, previous = 5
    }

    private let sendCommand: (@convention(c) (Int, AnyObject?) -> Void)?
    private let setElapsed: (@convention(c) (Double) -> Void)?
    private let setShuffle: (@convention(c) (Int) -> Void)?
    private let setRepeat: (@convention(c) (Int) -> Void)?

    init() {
        let bundle = CFBundleCreate(kCFAllocatorDefault,
                                    NSURL(fileURLWithPath: "/System/Library/PrivateFrameworks/MediaRemote.framework"))
        func function<T>(_ name: String, as type: T.Type) -> T? {
            guard let bundle, let pointer = CFBundleGetFunctionPointerForName(bundle, name as CFString) else { return nil }
            return unsafeBitCast(pointer, to: type)
        }
        sendCommand = function("MRMediaRemoteSendCommand", as: (@convention(c) (Int, AnyObject?) -> Void).self)
        setElapsed = function("MRMediaRemoteSetElapsedTime", as: (@convention(c) (Double) -> Void).self)
        setShuffle = function("MRMediaRemoteSetShuffleMode", as: (@convention(c) (Int) -> Void).self)
        setRepeat = function("MRMediaRemoteSetRepeatMode", as: (@convention(c) (Int) -> Void).self)
    }

    func send(_ command: Command) { sendCommand?(command.rawValue, nil) }
    func seek(to time: Double) { setElapsed?(time) }
    // MediaRemote: shuffle 1 off, 3 on; repeat 1 off, 2 one, 3 all
    func shuffle(_ on: Bool) { setShuffle?(on ? 3 : 1) }
    func repeatMode(_ mode: RepeatMode) { setRepeat?(mode.rawValue) }
}

/// Whether this Mac lets the adapter read Now Playing (it's refused on some macOS versions).
enum NowPlayingAvailability {
    /// Runs the adapter's self-test; false if it fails or takes over 10 s.
    static func check() async -> Bool {
        guard let script = Bundle.main.url(forResource: "mediaremote-adapter", withExtension: "pl"),
              let client = Bundle.main.url(forResource: "MediaRemoteAdapterTestClient", withExtension: nil),
              let framework = Bundle.main.privateFrameworksURL?.appendingPathComponent("MediaRemoteAdapter.framework")
        else { return false }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [script.path, framework.path, client.path, "test"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return await withCheckedContinuation { continuation in
            nonisolated(unsafe) var resumed = false
            let lock = NSLock()
            func finish(_ ok: Bool) {
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: ok)
            }
            process.terminationHandler = { finish($0.terminationStatus == 0) }
            do {
                try process.run()
            } catch {
                finish(false)
                return
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 10) {
                if process.isRunning { process.terminate() }
                finish(false)
            }
        }
    }
}
