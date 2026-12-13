//
//  MusicGestures.swift
//  NitNotch
//
//  Control music from the closed notch without opening it:
//  two-finger swipe left / right → next / previous, ⌥ + scroll → volume,
//  long-press → love the track.
//

import AppKit
import Defaults
import SwiftUI

/// Brief confirmation glyph after a gesture.
@MainActor
final class MusicFeedback: ObservableObject {
    static let shared = MusicFeedback()

    enum Kind: Hashable {
        case next, previous, loved, unloved, unavailable, failed

        var symbol: String {
            switch self {
            case .next: return "forward.end.fill"
            case .previous: return "backward.end.fill"
            case .loved: return "heart.fill"
            case .unloved: return "heart.slash"
            case .unavailable: return "heart"
            case .failed: return "exclamationmark.triangle.fill"
            }
        }

        var label: String {
            switch self {
            case .next: return "next"
            case .previous: return "back"
            case .loved: return "loved"
            case .unloved: return "unloved"
            case .unavailable: return "can't love here"
            case .failed: return "couldn't save"
            }
        }
    }

    @Published private(set) var current: Kind?
    private var hideTask: Task<Void, Never>?

    private init() {}

    func show(_ kind: Kind) {
        withAnimation(NitTheme.openSpring) { current = kind }
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.3))
            guard !Task.isCancelled else { return }
            withAnimation(NitTheme.openSpring) { self?.current = nil }
        }
    }
}

struct MusicGestures: ViewModifier {
    @EnvironmentObject var vm: NotchViewModel
    @ObservedObject var music = MusicManager.shared
    @Default(.musicGestures) private var enabled

    /// One swipe = one skip, however long the trackpad keeps reporting.
    @State private var swipeFired = false
    private let swipeThreshold: CGFloat = 40

    private var active: Bool {
        enabled && vm.notchState == .closed && !vm.hideOnClosed && music.isMusicActive
    }

    func body(content: Content) -> some View {
        content
            .panGesture(direction: .left) { translation, phase in
                handleSwipe(translation, phase, next: true)
            }
            .panGesture(direction: .right) { translation, phase in
                handleSwipe(translation, phase, next: false)
            }
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                    guard active else { return }
                    love()
                }
            )
            .background(OptionScrollMonitor { deltaY in
                guard active else { return false }
                // Scroll up = louder, in fine steps
                deltaY > 0 ? VolumeManager.shared.increase(stepDivisor: 4) : VolumeManager.shared.decrease(stepDivisor: 4)
                return true
            })
    }

    private func handleSwipe(_ translation: CGFloat, _ phase: NSEvent.Phase, next: Bool) {
        if phase == .ended {
            swipeFired = false
            return
        }
        guard active, !swipeFired, translation >= swipeThreshold else { return }
        swipeFired = true
        if next {
            music.nextTrack()
            MusicFeedback.shared.show(.next)
        } else {
            music.previousTrack()
            MusicFeedback.shared.show(.previous)
        }
    }

    private func love() {
        Task {
            if let loved = await TrackLove.toggle() {
                MusicFeedback.shared.show(loved ? .loved : .unloved)
            } else {
                MusicFeedback.shared.show(SpotifyStore.shared.lastFailure == nil ? .unavailable : .failed)
            }
        }
    }
}

/// ⌥ + vertical scroll over the notch window. The handler returns true to consume the event,
/// so the plain scroll-down-to-open gesture doesn't also fire.
private struct OptionScrollMonitor: NSViewRepresentable {
    let onScroll: (CGFloat) -> Bool

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.install(on: view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.onScroll = onScroll
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.remove()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onScroll: onScroll) }

    @MainActor final class Coordinator {
        var onScroll: (CGFloat) -> Bool
        private var monitor: Any?
        private var accumulated: CGFloat = 0
        /// Points of scroll per volume step.
        private let stepDistance: CGFloat = 12

        init(onScroll: @escaping (CGFloat) -> Bool) { self.onScroll = onScroll }

        func install(on view: NSView) {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self, weak view] event in
                guard let self, event.window === view?.window,
                      event.modifierFlags.contains(.option) else { return event }
                let delta = event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 8)
                accumulated += delta
                guard abs(accumulated) >= stepDistance else { return nil }
                let direction = accumulated
                accumulated = 0
                return self.onScroll(direction) ? nil : event
            }
        }

        func remove() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}
