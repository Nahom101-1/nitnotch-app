//
//  NotchDragWatch.swift
//  NitNotch
//
//  "Bigger drop area": dragging a file, link or text towards the top of a display that has
//  a notch opens that notch on the Tray, ready for the drop.
//

import AppKit
import Defaults

@MainActor
final class NotchDragWatch {
    private let displays: NotchDisplays
    private var detectors: [DragDetector] = []

    init(displays: NotchDisplays) {
        self.displays = displays
    }

    /// Starts again for the displays that have a notch now (or stops, if the setting is off).
    func refresh() {
        detectors.forEach { $0.stopMonitoring() }
        detectors = []
        guard Defaults[.expandedDragDetection] else { return }
        for screen in displays.screens {
            // Where an open notch would be, at the top centre of this display
            let area = CGRect(x: screen.frame.midX - openNotchSize.width / 2, y: screen.frame.maxY - openNotchSize.height,
                              width: openNotchSize.width, height: openNotchSize.height)
            let detector = DragDetector(notchRegion: area)
            detector.onDragEntersNotchRegion = { [weak self] in
                MainActor.assumeIsolated {
                    guard let notch = self?.displays.notch(on: screen) else { return }
                    notch.model.open()
                    NotchCoordinator.shared.currentView = .shelf
                }
            }
            detector.startMonitoring()
            detectors.append(detector)
        }
    }

    func stop() {
        detectors.forEach { $0.stopMonitoring() }
        detectors = []
    }
}
