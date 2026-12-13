//
//  FolderWatcher.swift
//  NitNotch
//
//  New screenshots and finished downloads land in the Tray. NitNotch is sandboxed, so
//  the user grants access to each folder once (a folder picker opened on it); a watcher
//  then listens to that folder with a file-system event source (no polling, no
//  Spotlight) and holds each new file that qualifies.
//

import AppKit
import Combine
import Defaults

extension Defaults.Keys {
    /// Hold finished downloads in the Tray.
    static let trayDownloads = Key<Bool>("trayDownloads", default: true)
    static let downloadsFolderBookmark = Key<Data?>("downloadsFolderBookmark", default: nil)
}

@MainActor
final class FolderWatcher: ObservableObject {
    enum Kind {
        case screenshots, downloads
    }

    static let screenshots = FolderWatcher(.screenshots)
    static let downloads = FolderWatcher(.downloads)

    let kind: Kind
    /// The folder access was granted for, if any.
    @Published private(set) var folder: URL?

    private var source: DispatchSourceFileSystemObject?
    private var accessing: URL?
    private var seen: Set<String> = []
    private var since = Date()
    private var scanTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    private init(_ kind: Kind) {
        self.kind = kind
    }

    var hasAccess: Bool { folder != nil }

    private var enabledKey: Defaults.Key<Bool> { kind == .screenshots ? .trayScreenshots : .trayDownloads }
    private var bookmarkKey: Defaults.Key<Data?> {
        kind == .screenshots ? .screenshotsFolderBookmark : .downloadsFolderBookmark
    }

    func start() {
        Defaults.publisher(enabledKey).map(\.newValue)
            .combineLatest(Defaults.publisher(.showShelf).map(\.newValue),
                           Defaults.publisher(bookmarkKey).map(\.newValue))
            .sink { [weak self] enabled, tray, bookmark in
                self?.setRunning(enabled && tray, bookmark: bookmark)
            }
            .store(in: &cancellables)
    }

    /// Asks the user to confirm the folder, which grants NitNotch access to it.
    func requestAccess() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = defaultFolder
        panel.prompt = "Allow"
        panel.message = kind == .screenshots
            ? "NitNotch keeps your new screenshots in the Tray. Choose the folder they're saved to."
            : "NitNotch keeps finished downloads in the Tray. Choose your Downloads folder."
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.nitNotch.rawValue + 1)
        NSApp.activate(ignoringOtherApps: true)
        let key = bookmarkKey
        panel.begin { response in
            guard response == .OK, let url = panel.url,
                  let data = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil,
                                                   relativeTo: nil) else { return }
            Defaults[key] = data
        }
    }

    /// Screenshots: the user's choice in the Screenshot app, else the Desktop. Downloads: ~/Downloads.
    var defaultFolder: URL {
        let home = URL(fileURLWithPath: RealHome.path, isDirectory: true)
        guard kind == .screenshots else { return home.appendingPathComponent("Downloads", isDirectory: true) }
        if let location = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location") {
            let expanded = (location as NSString).expandingTildeInPath
                .replacingOccurrences(of: NSHomeDirectory(), with: RealHome.path)
            return URL(fileURLWithPath: expanded, isDirectory: true)
        }
        return home.appendingPathComponent("Desktop", isDirectory: true)
    }

    // MARK: - What qualifies

    /// True for files macOS wrote as a screenshot or screen recording.
    nonisolated static func isScreenCapture(_ url: URL) -> Bool {
        getxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) >= 0
    }

    /// Browsers' unfinished downloads; they're renamed when done.
    nonisolated static let partialExtensions: Set<String> = ["crdownload", "download", "part", "partial", "tmp", "opdownload"]

    /// A finished download: came from the internet (macOS marks those) and isn't a partial file.
    nonisolated static func isFinishedDownload(_ url: URL) -> Bool {
        guard !partialExtensions.contains(url.pathExtension.lowercased()) else { return false }
        return getxattr(url.path, "com.apple.quarantine", nil, 0, 0, 0) >= 0
    }

    // MARK: - Watching

    private func setRunning(_ on: Bool, bookmark: Data?) {
        stop()
        guard let bookmark else { folder = nil; return }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: .withSecurityScope,
                                 relativeTo: nil, bookmarkDataIsStale: &stale) else { folder = nil; return }
        folder = url
        if stale, let fresh = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil,
                                                    relativeTo: nil) {
            Defaults[bookmarkKey] = fresh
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
            // Files are written under a temporary name, then renamed; look once things settle
            self?.scanTask?.cancel()
            self?.scanTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                await self?.scan()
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

    private func scan() async {
        guard let folder else { return }
        let keys: [URLResourceKey] = [.creationDateKey, .isDirectoryKey, .fileSizeKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys,
                                                                   options: [.skipsHiddenFiles])) ?? []
        for file in files where !seen.contains(file.path) {
            guard let values = try? file.resourceValues(forKeys: Set(keys)),
                  let created = values.creationDate, created >= since, values.isDirectory != true else { continue }
            switch kind {
            case .screenshots:
                guard Self.isScreenCapture(file) else { continue }
            case .downloads:
                guard Self.isFinishedDownload(file), await Self.sizeHasSettled(file, size: values.fileSize) else { continue }
            }
            guard !seen.contains(file.path) else { continue }
            seen.insert(file.path)
            hold(file)
        }
    }

    /// Some apps write the final name before the last bytes: wait until the size stops changing.
    private static func sizeHasSettled(_ file: URL, size: Int?) async -> Bool {
        try? await Task.sleep(for: .seconds(1))
        let now = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
        return now != nil && now == size
    }

    private func hold(_ file: URL) {
        guard let bookmark = try? Bookmark(url: file) else { return }
        switch kind {
        case .screenshots:
            ShelfStateViewModel.shared.hold(ShelfItem(kind: .file(bookmark: bookmark.data), source: .screenshot))
            Metrics.shared.count(.screenshotsHeld)
            PingCenter.shared.post(title: "Screenshot in Tray", detail: nil, status: .info)
        case .downloads:
            ShelfStateViewModel.shared.hold(ShelfItem(kind: .file(bookmark: bookmark.data), source: .downloaded))
            Metrics.shared.count(.downloadsHeld)
            PingCenter.shared.post(title: "Downloaded", detail: file.lastPathComponent, status: .info)
        }
    }
}
