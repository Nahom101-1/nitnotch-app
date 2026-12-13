//
//  PanGesture.swift
//  NitNotch
//
//  A one-direction pan on the notch: a click-drag, or a two-finger scroll on the trackpad
//  (or a mouse wheel). Used to pull the notch open (down) and push it closed (up).
//

import AppKit
import SwiftUI

enum PanDirection {
    case left, right, up, down

    var isHorizontal: Bool { self == .left || self == .right }

    /// Movement in this direction is positive.
    func along(dx: CGFloat, dy: CGFloat) -> CGFloat {
        switch self {
        case .right: dx
        case .left: -dx
        case .down: dy
        case .up: -dy
        }
    }
}

/// Adds up scroll deltas into a pan. Pure, so its feel can be tested.
struct ScrollPan {
    enum Event: Equatable { case began(CGFloat), changed(CGFloat), ended(CGFloat) }

    let direction: PanDirection
    let threshold: CGFloat
    private(set) var distance: CGFloat = 0
    private(set) var isActive = false

    /// Wheel mice report a few big steps; trackpads many small ones. Scaled to feel alike.
    static let wheelScale: CGFloat = 8
    /// The pan's axis must lead the other by this much, so diagonal scrolls don't count.
    static let dominance: CGFloat = 1.5
    static let noise: CGFloat = 0.2

    init(direction: PanDirection, threshold: CGFloat) {
        self.direction = direction
        self.threshold = threshold
    }

    mutating func scroll(dx: CGFloat, dy: CGFloat, precise: Bool) -> Event? {
        let (main, cross) = direction.isHorizontal ? (abs(dx), abs(dy)) : (abs(dy), abs(dx))
        guard main >= Self.dominance * cross else { return nil }
        let step = direction.along(dx: dx, dy: dy) * (precise ? 1 : Self.wheelScale)
        guard abs(step) > Self.noise else { return nil }
        // Going the other way starts over
        distance = step > 0 ? distance + step : 0
        if isActive { return .changed(distance) }
        guard distance >= threshold else { return nil }
        isActive = true
        return .began(distance)
    }

    /// The fingers lifted, or the scroll went quiet.
    mutating func end() -> Event {
        defer { distance = 0; isActive = false }
        return .ended(isActive ? distance : 0)
    }
}

extension View {
    /// Calls `action` with how far the pan has gone and its phase.
    func panGesture(direction: PanDirection, threshold: CGFloat = 4,
                    action: @escaping (CGFloat, NSEvent.Phase) -> Void) -> some View {
        gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let distance = direction.along(dx: value.translation.width, dy: value.translation.height)
                    if distance >= threshold { action(distance, .changed) }
                }
                .onEnded { _ in action(0, .ended) }
        )
        .background(ScrollPanMonitor(pan: ScrollPan(direction: direction, threshold: threshold), action: action))
    }
}

/// Watches scrolls over this view's window (only while it exists).
private struct ScrollPanMonitor: NSViewRepresentable {
    let pan: ScrollPan
    let action: (CGFloat, NSEvent.Phase) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(pan: pan, action: action) }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.watch(view)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) { coordinator.stop() }

    @MainActor
    final class Coordinator {
        private var pan: ScrollPan
        private let action: (CGFloat, NSEvent.Phase) -> Void
        private var monitor: Any?
        private var quiet: Task<Void, Never>?

        init(pan: ScrollPan, action: @escaping (CGFloat, NSEvent.Phase) -> Void) {
            self.pan = pan
            self.action = action
        }

        func watch(_ view: NSView) {
            stop()
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self, weak view] event in
                if let self, event.window === view?.window { self.handle(event) }
                return event
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            quiet?.cancel()
            _ = pan.end()
        }

        private func handle(_ event: NSEvent) {
            if event.phase == .ended || event.momentumPhase == .ended {
                quiet?.cancel()
                return send(pan.end())
            }
            if let next = pan.scroll(dx: event.scrollingDeltaX, dy: event.scrollingDeltaY,
                                     precise: event.hasPreciseScrollingDeltas) {
                send(next)
            }
            // Mouse wheels have no "ended" phase: a short silence ends the pan
            quiet?.cancel()
            quiet = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(300))
                guard let self, !Task.isCancelled else { return }
                self.send(self.pan.end())
            }
        }

        private func send(_ event: ScrollPan.Event) {
            switch event {
            case .began(let distance): action(distance, .began)
            case .changed(let distance): action(distance, .changed)
            case .ended(let distance): action(distance, .ended)
            }
        }
    }
}
