//
//  NotchViewModel.swift
//  NitNotch
//
//  One notch on one display: open or closed, its size and shape there, whether a drag is
//  heading for it, and whether it steps aside for a full-screen app.
//

import Combine
import Defaults
import SwiftUI

@MainActor
final class NotchViewModel: NSObject, ObservableObject {
    @Published private(set) var notchState: NotchState = .closed
    @Published var screenUUID: String?

    /// The current size (open or closed); `closedNotchSize` is what it closes to.
    @Published var notchSize: CGSize = getClosedNotchSize()
    @Published var closedNotchSize: CGSize = getClosedNotchSize()
    /// What the closed notch is on this screen: the real notch, NitNotch's own, or a pill.
    @Published var notchKind: NotchGeometry.Kind = notchGeometry().kind

    /// Hovering the closed notch: it grows a little to show the next fact before opening.
    @Published var isPeeking = false
    /// A full-screen app is in front on this display (and the setting says to step aside).
    @Published var hideOnClosed = true

    // Drops
    @Published var dragDetectorTargeting = false
    @Published var generalDropTargeting = false
    @Published var dropZoneTargeting = false
    @Published var dropEvent = false
    @Published private(set) var anyDropZoneTargeting = false

    // Things that keep the open notch open
    @Published var isHoveringCalendar = false
    @Published var isBatteryPopoverActive = false

    @Published var isCameraExpanded = false

    private let coordinator = NotchCoordinator.shared
    private var cancellables: Set<AnyCancellable> = []
    /// Opening refreshes the music; opening again right away shouldn't run another script.
    private var lastOpenRefresh = Date.distantPast

    init(screenUUID: String? = nil) {
        super.init()
        self.screenUUID = screenUUID
        let geometry = notchGeometry(screenUUID: screenUUID)
        notchSize = geometry.size
        closedNotchSize = geometry.size
        notchKind = geometry.kind

        Publishers.CombineLatest3($dropZoneTargeting, $dragDetectorTargeting, $generalDropTargeting)
            .map { $0 || $1 || $2 }
            .removeDuplicates()
            .sink { [weak self] in self?.anyDropZoneTargeting = $0 }
            .store(in: &cancellables)

        // Step aside while a full-screen app is in front on this display, if the setting says so
        Publishers.CombineLatest3(
            $screenUUID.compactMap { $0 }.removeDuplicates(),
            FullscreenMediaDetector.shared.$fullscreenStatus.removeDuplicates(),
            Defaults.publisher(.hideNotchOption).map { $0.newValue != .never }.removeDuplicates()
        )
        .map { screen, fullScreen, enabled in enabled && fullScreen[screen] == true }
        .removeDuplicates()
        .receive(on: RunLoop.main)
        .sink { [weak self] hide in withAnimation(NitMotion.morph) { self?.hideOnClosed = hide } }
        .store(in: &cancellables)
    }

    /// The closed notch's height now: 0 when NitNotch's own notch or pill steps aside for a
    /// full-screen app (a real notch stays; it's black hardware anyway).
    var effectiveClosedNotchHeight: CGFloat {
        hideOnClosed && notchKind != .hardwareNotch ? 0 : closedNotchSize.height
    }

    /// With "hide title bar" on, the strip between a short notch and the menu bar's bottom.
    var chinHeight: CGFloat {
        guard Defaults[.hideTitleBar], notchState == .closed, effectiveClosedNotchHeight > 0,
              let screen = screenUUID.flatMap(NSScreen.screen(withUUID:)) else { return 0 }
        return max(0, screen.frame.maxY - screen.visibleFrame.maxY - effectiveClosedNotchHeight)
    }

    func toggleCameraPreview() {
        Task { @MainActor in isCameraExpanded = await WebcamManager.shared.toggle() }
    }

    @MainActor
    func open() {
        let wasClosed = notchState == .closed
        // One spring for every way of opening (hover, click, swipe, shortcut, drop)
        withAnimation(NitMotion.open) {
            notchSize = openNotchSize
            notchState = .open
            isPeeking = false
        }
        guard wasClosed else { return }
        Metrics.shared.count(.notchOpens)
        // The tab is chosen per opening, not on close: with a notch on every display, the
        // others closing mustn't reset this one's tab
        if !ShelfStateViewModel.shared.isEmpty && Defaults[.openShelfByDefault] {
            coordinator.currentView = .shelf
        } else if !coordinator.openLastTabByDefault {
            coordinator.currentView = .home
        }
        if Date().timeIntervalSince(lastOpenRefresh) > 2 {
            lastOpenRefresh = Date()
            MusicManager.shared.forceUpdate()
        }
    }

    @MainActor
    func close() {
        // Not from under a share menu or a sharing service
        guard !ShareCenter.shared.preventNotchClose else { return }
        withAnimation(NitMotion.close) {
            let geometry = notchGeometry(screenUUID: screenUUID)
            notchSize = geometry.size
            closedNotchSize = geometry.size
            notchKind = geometry.kind
            notchState = .closed
            isPeeking = false
            NotchWindow.acceptsKeyboard = false
            isBatteryPopoverActive = false
            coordinator.sneakPeek.show = false
        }
    }

    /// The welcome animation finished.
    @MainActor
    func closeHello() {
        withAnimation(NitMotion.close) {
            coordinator.helloAnimationRunning = false
            close()
        }
    }
}
