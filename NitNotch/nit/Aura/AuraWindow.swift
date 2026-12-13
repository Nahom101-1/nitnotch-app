//
//  AuraWindow.swift
//  NitNotch
//
//  A click-through panel behind the notch where the album-colour glow bleeds
//  "through the bezel" onto the desktop.
//

import AppKit
import Combine
import Defaults
import SwiftUI

final class AuraWindow: NSPanel {
    static let size = CGSize(width: 1000, height: 460)

    private var closeObserver: Any?
    private var sharingObserver: AnyCancellable?

    private init() {
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isMovable = false
        isReleasedWhenClosed = false
        collectionBehavior = [.fullScreenAuxiliary, .stationary, .canJoinAllSpaces, .ignoresCycle]
        appearance = NSAppearance(named: .darkAqua)
        // Hidden from screen recordings together with the notch
        sharingObserver = Defaults.publisher(.hideFromScreenRecording)
            .sink { [weak self] change in self?.sharingType = change.newValue ? .none : .readWrite }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Creates an aura for `notchWindow` as its child window, so it follows every move of
    /// the notch and is torn down when the notch window closes.
    @discardableResult
    static func attach(to notchWindow: NSWindow, viewModel: NotchViewModel) -> AuraWindow {
        let aura = AuraWindow()
        let hostingView = NSHostingView(rootView: AuraView().environmentObject(viewModel).ignoresSafeArea())
        hostingView.safeAreaRegions = []
        aura.contentView = hostingView
        aura.level = notchWindow.level

        let parent = notchWindow.frame
        aura.setFrameOrigin(NSPoint(x: parent.midX - size.width / 2, y: parent.maxY - size.height))
        notchWindow.addChildWindow(aura, ordered: .below)
        // Join the notch's own space so the glow also shows over full-screen apps
        NotchSpaceManager.shared.notchSpace.windows.insert(aura)

        aura.closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: notchWindow, queue: .main
        ) { [weak aura] _ in
            guard let aura else { return }
            if let observer = aura.closeObserver { NotificationCenter.default.removeObserver(observer) }
            aura.parent?.removeChildWindow(aura)
            NotchSpaceManager.shared.notchSpace.windows.remove(aura)
            aura.close()
        }
        return aura
    }
}
