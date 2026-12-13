//
//  ShareCenter.swift
//  NitNotch
//
//  Sending things from the Tray: the share menu, or straight to the service chosen in
//  Settings → Tray (AirDrop by default). While a menu, a file panel or a service is up the
//  notch stays open; while AirDrop sends, the closed notch shows it.
//

import AppKit
import Combine
import UniformTypeIdentifiers

/// A way to share: a service by its title, or the system's share menu.
struct ShareTarget: Identifiable, Hashable, Sendable {
    var id: String
    var imageData: Data?
    var supportsRawText: Bool

    static let shareMenu = ShareTarget(id: "System Share Menu", imageData: nil, supportsRawText: true)
    static let airDropID = "AirDrop"
}

extension Notification.Name {
    /// Sharing ended: the notch may close again.
    static let sharingDidFinish = Notification.Name("NitNotchSharingDidFinish")
}

@MainActor
final class ShareCenter: ObservableObject {
    static let shared = ShareCenter()

    /// AirDrop first, the share menu last.
    @Published private(set) var availableProviders: [ShareTarget] = [.shareMenu]
    @Published private(set) var isPickerOpen = false
    /// A share menu, file panel or service is up; the notch shouldn't close under it.
    @Published private(set) var preventNotchClose = false
    @Published private(set) var airDropItemCount = 0
    var isAirDropping: Bool { airDropItemCount > 0 }

    private var services: [String: NSSharingService] = [:]
    private var sessions = 0 {
        didSet {
            let busy = sessions > 0
            guard busy != preventNotchClose else { return }
            preventNotchClose = busy
            if !busy { NotificationCenter.default.post(name: .sharingDidFinish, object: nil) }
        }
    }
    private var accessing: [URL] = []
    private var current: ShareSession?
    private var anchorWindow: NSPanel?
    private var airDropTimeout: Task<Void, Never>?

    private init() {
        Task { await discoverAvailableProviders() }
    }

    // MARK: - Targets

    func discoverAvailableProviders() async {
        let found = NSSharingService.sharingServices(forItems: [URL(string: "https://example.com")!, "text" as NSString])
        var seen = Set<String>()
        var targets: [ShareTarget] = []
        for service in found where seen.insert(service.title).inserted {
            services[service.title] = service
            targets.append(ShareTarget(id: service.title, imageData: Self.iconPNG(service.image),
                                       supportsRawText: service.canPerform(withItems: ["text"])))
        }
        availableProviders = Self.ordered(targets)
    }

    /// A service's icon at the size settings shows it. Its full TIFF holds every
    /// representation up to 1024 pt, tens of megabytes per service.
    private static func iconPNG(_ image: NSImage, side: Int = 64) -> Data? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }

    /// AirDrop first, then the rest as macOS lists them, the share menu last.
    nonisolated static func ordered(_ targets: [ShareTarget]) -> [ShareTarget] {
        let airDrop = targets.filter { $0.id == ShareTarget.airDropID }
        let others = targets.filter { $0.id != ShareTarget.airDropID && $0.id != ShareTarget.shareMenu.id }
        return airDrop + others + [.shareMenu]
    }

    /// The target saved in settings, or the share menu if it's gone.
    func target(named id: String) -> ShareTarget {
        availableProviders.first { $0.id == id } ?? .shareMenu
    }

    // MARK: - Sharing

    /// Shares files, links or text through `target`, anchoring any menu to `view` (or the pointer).
    func shareFilesOrText(_ items: [Any], using target: ShareTarget, from view: NSView?) async {
        stopAccessing()
        accessing = items.compactMap { $0 as? URL }.filter { $0.isFileURL && $0.startAccessingSecurityScopedResource() }
        let session = ShareSession(center: self)
        current = session

        // Services take the plain items; preview wrappers are only for the share menu's header
        let plain: [Any] = items.map { ($0 as? NSPreviewRepresentingActivityItem)?.item ?? $0 }
        if target.id != ShareTarget.shareMenu.id, let service = services[target.id], service.canPerform(withItems: plain) {
            service.delegate = session
            session.serviceBegan()
            service.perform(withItems: plain)
            return
        }
        let picker = NSSharingServicePicker(items: items)
        picker.delegate = session
        session.pickerBegan()
        // A view without a window would show nothing at all
        guard let anchor = view?.window != nil ? view : pointerAnchor() else { return session.finish() }
        picker.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
    }

    /// The Tray's share target was clicked: choose files, then share them.
    func showFilePicker(for target: ShareTarget, from view: NSView?) async {
        guard !isPickerOpen else { return }
        isPickerOpen = true
        sessions += 1
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.title = target.id == ShareTarget.shareMenu.id ? "Choose files to share" : "Choose files to send with \(target.id)"
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.nitNotch.rawValue + 1)
        NSApp.activate(ignoringOtherApps: true)
        let response = await withCheckedContinuation { continuation in
            panel.begin { continuation.resume(returning: $0) }
            panel.orderFrontRegardless()
        }
        isPickerOpen = false
        if response == .OK, !panel.urls.isEmpty {
            await shareFilesOrText(panel.urls, using: target, from: view)
        }
        sessions -= 1
    }

    /// Things dropped on the share target: text alone, or the links and files.
    func shareDroppedFiles(_ providers: [NSItemProvider], using target: ShareTarget, from view: NSView?) async {
        let dropped = await DropReader.read(providers)
        if case .text(let text)? = dropped.first(where: { if case .text = $0 { true } else { false } }) {
            if target.supportsRawText {
                await shareFilesOrText([text], using: target, from: view)
            } else if let file = await TemporaryFileStorageService.shared.createTempFile(for: .text(text)) {
                await shareFilesOrText([file], using: target, from: view)
            }
            return
        }
        let items: [Any] = dropped.compactMap {
            switch $0 {
            case .file(let url), .link(let url): url
            default: nil
            }
        }
        if !items.isEmpty { await shareFilesOrText(items, using: target, from: view) }
    }

    // MARK: - Session bookkeeping (called by ShareSession)

    fileprivate func began() { sessions += 1 }

    fileprivate func ended(_ session: ShareSession) {
        sessions = max(sessions - 1, 0)
        if current === session {
            current = nil
            stopAccessing()
            anchorWindow?.orderOut(nil)
            anchorWindow = nil
        }
    }

    fileprivate func airDropStarted(items: Int) {
        airDropItemCount = max(items, 1)
        airDropTimeout?.cancel()
        // macOS doesn't always report the end of an AirDrop
        airDropTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(90))
            if !Task.isCancelled { self?.airDropItemCount = 0 }
        }
    }

    fileprivate func airDropEnded() {
        airDropTimeout?.cancel()
        airDropItemCount = 0
    }

    private func stopAccessing() {
        accessing.forEach { $0.stopAccessingSecurityScopedResource() }
        accessing = []
    }

    /// An invisible point under the pointer for the share menu to hang from.
    private func pointerAnchor() -> NSView? {
        let point = NSEvent.mouseLocation
        let panel = NSPanel(contentRect: NSRect(x: point.x, y: point.y, width: 1, height: 1),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.nitNotch.rawValue + 1)
        panel.orderFrontRegardless()
        anchorWindow = panel
        return panel.contentView
    }
}

/// One share, from the menu or service opening to it finishing. Keeps the notch open
/// meanwhile and reports AirDrop.
@MainActor
private final class ShareSession: NSObject, NSSharingServicePickerDelegate, NSSharingServiceDelegate {
    private weak var center: ShareCenter?
    private var counted = false
    private var finished = false
    private var serviceTimeout: Task<Void, Never>?

    init(center: ShareCenter) {
        self.center = center
    }

    func pickerBegan() { count() }

    func serviceBegan() {
        count()
        // Some services never call back; don't hold the notch open for them
        serviceTimeout?.cancel()
        serviceTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { self?.finish() }
        }
    }

    private func count() {
        guard !counted else { return }
        counted = true
        center?.began()
    }

    func finish() {
        guard !finished else { return }
        finished = true
        serviceTimeout?.cancel()
        if counted { center?.ended(self) }
    }

    // MARK: Picker

    nonisolated func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        MainActor.assumeIsolated {
            guard let service else { return finish() }  // dismissed
            service.delegate = self
            serviceBegan()
        }
    }

    // MARK: Service

    nonisolated func sharingService(_ service: NSSharingService, willShareItems items: [Any]) {
        let count = items.count
        let airDrop = Self.isAirDrop(service)
        MainActor.assumeIsolated {
            self.count()
            if airDrop { center?.airDropStarted(items: count) }
        }
    }

    nonisolated func sharingService(_ service: NSSharingService, didShareItems items: [Any]) {
        let airDrop = Self.isAirDrop(service)
        MainActor.assumeIsolated {
            if airDrop { center?.airDropEnded() }
            finish()
        }
    }

    nonisolated func sharingService(_ service: NSSharingService, didFailToShareItems items: [Any], error: Error) {
        let airDrop = Self.isAirDrop(service)
        MainActor.assumeIsolated {
            if airDrop { center?.airDropEnded() }
            finish()
        }
    }

    nonisolated private static func isAirDrop(_ service: NSSharingService) -> Bool {
        service.title == ShareTarget.airDropID || service == NSSharingService(named: .sendViaAirDrop)
    }
}
