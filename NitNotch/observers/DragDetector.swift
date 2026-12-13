//
//  DragDetector.swift
//  NitNotch
//
//  Notices a file, link or text being dragged towards the notch from another app, so the
//  notch can open to catch it. Global mouse monitors see the drag; the drag pasteboard
//  says whether anything droppable is being carried. That's checked only on the first few
//  drag events of each press (it's filled as the drag starts), not on every one: most
//  drags are text selections and window moves.
//

import AppKit
import UniformTypeIdentifiers

/// Decides, event by event, whether a press-and-drag carries something into the region.
struct DragTracking {
    enum Event: Equatable { case entered, exited }

    /// How many drag events to wait for droppable content before deciding there's none.
    static let patience = 15

    private(set) var carrying = false
    private var pressed = false
    private var checks = 0
    private var inside = false

    mutating func press() {
        self = DragTracking()
        pressed = true
    }

    /// `hasContent` is asked only while still undecided.
    mutating func drag(at point: CGPoint, in region: CGRect, hasContent: () -> Bool) -> Event? {
        guard pressed else { return nil }
        if !carrying {
            guard checks < Self.patience else { return nil }
            checks += 1
            guard hasContent() else { return nil }
            carrying = true
        }
        let now = region.contains(point)
        defer { inside = now }
        if now && !inside { return .entered }
        if !now && inside { return .exited }
        return nil
    }

    mutating func release() {
        self = DragTracking()
    }
}

final class DragDetector {
    var onDragEntersNotchRegion: (() -> Void)?
    var onDragExitsNotchRegion: (() -> Void)?

    private let region: CGRect
    private var tracking = DragTracking()
    private var monitors: [Any] = []
    private let pasteboard = NSPasteboard(name: .drag)
    private var countAtPress = 0

    private static let droppable: [NSPasteboard.PasteboardType] = [.fileURL, .init(UTType.url.identifier), .string]

    init(notchRegion: CGRect) {
        region = notchRegion
    }

    func startMonitoring() {
        stopMonitoring()
        let down = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            guard let self else { return }
            self.countAtPress = self.pasteboard.changeCount
            self.tracking.press()
        }
        let drag = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [weak self] _ in
            guard let self else { return }
            let event = self.tracking.drag(at: NSEvent.mouseLocation, in: self.region) {
                // New drag content since the press, of a kind the Tray takes
                self.pasteboard.changeCount != self.countAtPress
                    && self.pasteboard.types?.contains(where: Self.droppable.contains) == true
            }
            switch event {
            case .entered: self.onDragEntersNotchRegion?()
            case .exited: self.onDragExitsNotchRegion?()
            case nil: break
            }
        }
        let up = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
            self?.tracking.release()
        }
        monitors = [down, drag, up].compactMap { $0 }
    }

    func stopMonitoring() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        tracking.release()
    }

    deinit {
        stopMonitoring()
    }
}
