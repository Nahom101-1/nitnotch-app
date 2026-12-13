//
//  ScreenshotWatcher.swift
//  NitNotch
//
//  New screenshots land in the Tray. NitNotch is sandboxed, so the user grants access to
//  the screenshots folder once (a folder picker opened on it); the watcher then listens
//  to that folder with a file-system event source (no polling, no Spotlight) and holds
//  each new file macOS marks as a screen capture.
//

import AppKit
import Combine
import Defaults

@MainActor
final class ScreenshotWatcher: ObservableObject {
    static let shared = ScreenshotWatcher()

    /// The folder access was granted for, if any.
    @Published private(set) var folder: URL?

    private var source: DispatchSourceFileSystemObject?
    private var accessing: URL?
    private var seen: Set<String> = []
    private var since = Date()
    private var scanTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    private init() {}

    var hasAccess: Bool { folder != nil }

    func start() {
        Defaults.publisher(.trayScreenshots).map(\.newValue)
            .combineLatest(Defaults.publisher(.showShelf).map(\.newValue),
                           Defaults.publisher(.screenshotsFolderBookmark).map(\.newValue))
            .sink { [weak self] screenshots, tray, bookmark in
                self?.setRunning(screenshots && tray, bookmark: bookmark)
            }
            .store(in: &cancellables)
    }

    /// Asks the user to confirm the screenshots folder, which grants NitNotch access to it.
    func requestAccess() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = Self.defaultFolder
        panel.prompt = "Allow"
        panel.message = "NitNotch keeps your new screenshots in the Tray. Choose the folder they're saved to."
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.nitNotch.rawValue + 1)
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            guard response == .OK, let url = panel.url,
                  let data = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil,
                                                   relativeTo: nil) else { return }
            Defaults[.screenshotsFolderBookmark] = data
        }
    }

    /// Where macOS saves screenshots: the user's choice in the Screenshot app, else the Desktop.
    static var defaultFolder: URL {
        let home = URL(fileURLWithPath: realHome, isDirectory: true)
        if let location = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location") {
            let expanded = (location as NSString).expandingTildeInPath
                .replacingOccurrences(of: NSHomeDirectory(), with: realHome)
            return URL(fileURLWithPath: expanded, isDirectory: true)
        }
        return home.appendingPathComponent("Desktop", isDirectory: true)
    }

    /// The user's home, not the sandbox container's.
    private static var realHome: String {
        getpwuid(getuid()).flatMap { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
    }

    /// True for files macOS wrote as a screenshot or screen recording.
    nonisolated static func isScreenCapture(_ url: URL) -> Bool {
        getxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) >= 0
    }

    private func setRunning(_ on: Bool, bookmark: Data?) {
        stop()
        guard let bookmark else { folder = nil; return }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: .withSecurityScope,
                                 relativeTo: nil, bookmarkDataIsStale: &stale) else { folder = nil; return }
        folder = url
        if stale, let fresh = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil,
                                                    relativeTo: nil) {
            Defaults[.screenshotsFolderBookmark] = fresh
            return // the publisher calls back with the fresh bookmark
        }
        guard on, url.startAccessingSecurityScopedResource() else { return }
        accessing = url
        since = Date()
        seen = []
        let descriptor = open(url.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in
            // macOS writes a hidden file, then renames it; look once things settle
            self?.scanTask?.cancel()
            self?.scanTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                self?.scan()
            }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
    }

    private func stop() {
        source?.cancel()
        source = nil
        scanTask?.cancel()
        accessing?.stopAccessingSecurityScopedResource()
        accessing = nil
    }

    private func scan() {
        guard let folder else { return }
        let keys: [URLResourceKey] = [.creationDateKey, .isHiddenKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys,
                                                                   options: [.skipsHiddenFiles])) ?? []
        for file in files where !seen.contains(file.path) {
            guard let created = try? file.resourceValues(forKeys: Set(keys)).creationDate, created >= since,
                  Self.isScreenCapture(file) else { continue }
            seen.insert(file.path)
            guard let bookmark = try? Bookmark(url: file) else { continue }
            ShelfStateViewModel.shared.hold(ShelfItem(kind: .file(bookmark: bookmark.data), source: .screenshot))
            Metrics.shared.count(.screenshotsHeld)
            PingCenter.shared.post(title: "Screenshot in Tray", detail: nil, status: .info)
        }
    }
}
