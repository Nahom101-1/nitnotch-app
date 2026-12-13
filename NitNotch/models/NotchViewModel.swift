//
//  NotchViewModel.swift
//  NitNotch
//
//  Created by Harsh Vardhan  Goswami  on 04/08/24.
//

import Combine
import Defaults
import SwiftUI

class NotchViewModel: NSObject, ObservableObject {
    @ObservedObject var coordinator = NotchCoordinator.shared
    @ObservedObject var detector = FullscreenMediaDetector.shared

    let animationLibrary: NotchAnimations = .init()
    let animation: Animation?

    @Published var contentType: ContentType = .normal
    @Published private(set) var notchState: NotchState = .closed

    @Published var dragDetectorTargeting: Bool = false
    @Published var generalDropTargeting: Bool = false
    @Published var dropZoneTargeting: Bool = false
    @Published var dropEvent: Bool = false
    @Published var anyDropZoneTargeting: Bool = false
    var cancellables: Set<AnyCancellable> = []
    
    @Published var hideOnClosed: Bool = true

    @Published var edgeAutoOpenActive: Bool = false
    @Published var isHoveringCalendar: Bool = false
    @Published var isBatteryPopoverActive: Bool = false
    /// Hovering the closed notch: it grows a little to show the next fact before opening.
    @Published var isPeeking: Bool = false

    @Published var screenUUID: String?

    @Published var notchSize: CGSize = getClosedNotchSize()
    @Published var closedNotchSize: CGSize = getClosedNotchSize()
    /// What the closed notch is on this screen: the real notch, NitNotch's own, or a pill.
    @Published var notchKind: NotchGeometry.Kind = notchGeometry().kind
    
    let webcamManager = WebcamManager.shared
    @Published var isCameraExpanded: Bool = false
    
    deinit {
        destroy()
    }

    func destroy() {
        cancellables.forEach { $0.cancel() }
        cancellables.removeAll()
    }

    init(screenUUID: String? = nil) {
        animation = animationLibrary.animation

        super.init()
        
        self.screenUUID = screenUUID
        notchSize = getClosedNotchSize(screenUUID: screenUUID)
        closedNotchSize = notchSize
        notchKind = notchGeometry(screenUUID: screenUUID).kind

        Publishers.CombineLatest3($dropZoneTargeting, $dragDetectorTargeting, $generalDropTargeting)
            .map { shelf, drag, general in
                shelf || drag || general
            }
            .assign(to: \.anyDropZoneTargeting, on: self)
            .store(in: &cancellables)
        
        setupDetectorObserver()
    }
    
    private func setupDetectorObserver() {
        // Publisher for the user’s fullscreen detection setting
        let enabledPublisher = Defaults
            .publisher(.hideNotchOption)
            .map(\.newValue)
            .map { $0 != .never }
            .removeDuplicates()

        // Publisher for the current screen UUID (non-nil, distinct)
        let screenPublisher = $screenUUID
            .compactMap { $0 }
            .removeDuplicates()

        // Publisher for fullscreen status dictionary
        let fullscreenStatusPublisher = detector.$fullscreenStatus
            .removeDuplicates()

        // Combine all three: screen UUID, fullscreen status, and enabled setting
        Publishers.CombineLatest3(screenPublisher, fullscreenStatusPublisher, enabledPublisher)
            .map { screenUUID, fullscreenStatus, enabled in
                let isFullscreen = fullscreenStatus[screenUUID] ?? false
                return enabled && isFullscreen
            }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] shouldHide in
                withAnimation(NitMotion.morph) {
                    self?.hideOnClosed = shouldHide
                }
            }
            .store(in: &cancellables)
    }

    // Computed property for effective notch height
    var effectiveClosedNotchHeight: CGFloat {
        // In full screen, a real notch stays (it's black hardware anyway); NitNotch's own
        // notch or pill gets out of the way
        hideOnClosed && notchKind != .hardwareNotch ? 0 : closedNotchSize.height
    }

    var chinHeight: CGFloat {
        if !Defaults[.hideTitleBar] {
            return 0
        }

        guard let currentScreen = screenUUID.flatMap({ NSScreen.screen(withUUID: $0) }) else {
            return 0
        }

        if notchState == .open { return 0 }

        let menuBarHeight = currentScreen.frame.maxY - currentScreen.visibleFrame.maxY
        let currentHeight = effectiveClosedNotchHeight

        if currentHeight == 0 { return 0 }

        return max(0, menuBarHeight - currentHeight)
    }

    func toggleCameraPreview() {
        Task { isCameraExpanded = await webcamManager.toggle() }
    }
    

    /// Last music refresh on open; opening repeatedly shouldn't fire an AppleScript each time.
    private var lastOpenRefresh = Date.distantPast

    func open() {
        let wasClosed = notchState == .closed
        // One spring for every way of opening (hover, click, swipe, shortcut, drop)
        withAnimation(NitMotion.open) {
            self.notchSize = openNotchSize
            self.notchState = .open
            self.isPeeking = false
        }
        guard wasClosed else { return }
        Metrics.shared.count(.notchOpens)

        // The starting tab is chosen here, per opening, rather than on close: in multi-display
        // mode every other notch closes too, and that mustn't reset the tab of this open one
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

    func close() {
        // Do not close while a share picker or sharing service is active
        if SharingStateManager.shared.preventNotchClose {
            return
        }
        // Callers used to close without an animation, so only part of the notch animated
        withAnimation(NitMotion.close) {
            let geometry = notchGeometry(screenUUID: self.screenUUID)
            self.notchSize = geometry.size
            self.closedNotchSize = geometry.size
            self.notchKind = geometry.kind
            self.notchState = .closed
            self.isPeeking = false
            NotchWindow.acceptsKeyboard = false
            self.isBatteryPopoverActive = false
            self.coordinator.sneakPeek.show = false
            self.edgeAutoOpenActive = false
        }
    }

    func closeHello() {
        Task { @MainActor in
            withAnimation(NitMotion.close) {
                coordinator.helloAnimationRunning = false
                close()
            }
        }
    }
}
