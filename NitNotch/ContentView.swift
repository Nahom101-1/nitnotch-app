//
//  ContentView.swift
//  NitNotch
//
//  One notch: the black shape at the top of the screen and everything in it. Closed, it
//  shows a glyph row (music, a timer, an alert…), maybe a peek or the lyrics under it.
//  Open, a header with tabs and the tab's page (music, Tray, calendar), or the paywall or
//  a call check when those take over. Hover opens it, leaving closes it; drags, scrolls,
//  clicks and Escape do the rest.
//

import Defaults
import SwiftUI

@MainActor
struct ContentView: View {
    @EnvironmentObject var vm: NotchViewModel
    @ObservedObject private var coordinator = NotchCoordinator.shared
    @ObservedObject private var music = MusicManager.shared
    /// Any change to what the closed notch could show redraws it.
    @ObservedObject private var glyphSources = GlyphSources.shared
    @ObservedObject private var licence = LicenceStore.shared
    @ObservedObject private var callCheck = CallCheck.shared

    @Default(.extendHoverArea) private var extendHoverArea
    @Default(.enableGestures) private var gesturesOn
    @Default(.closeGestureEnabled) private var closeGestureOn
    @Default(.notchMaterial) private var material
    @Default(.christmasTheme) private var christmasTheme

    @State private var isHovering = false
    @State private var hoverTask: Task<Void, Never>?
    @State private var dropTask: Task<Void, Never>?
    /// How far a pull-to-open or push-to-close has gone, for the stretch while it happens.
    @State private var pull: CGFloat = 0
    @State private var haptic = false
    @State private var lastClosedGlyph: GlyphKind?
    @Namespace private var albumArtNamespace

    private var isOpen: Bool { vm.notchState == .open }
    private var festive: Bool { FestiveSeason.showsNow(enabled: christmasTheme) }
    /// Chases when the notch has something to say; pulses with the music.
    private var garlandMood: Garland.Mood {
        switch glyph {
        case nil, .christmas: return .idle
        case .nowPlaying, .nowPlayingTitle, .lyrics: return music.isPlaying ? .music : .idle
        default: return .chase
        }
    }
    private var garlandColors: [Color] {
        garlandMood == .music ? Array((music.ink.gradient + [music.ink.accent]).prefix(5)) : NitTheme.festiveBulbs
    }
    private var glyph: GlyphKind? { GlyphResolver.current(vm: vm) }
    private var glyphHeight: CGFloat { max(vm.effectiveClosedNotchHeight - 12, 14) }

    var body: some View {
        VStack(spacing: 0) {
            notch
                .frame(height: isOpen ? vm.notchSize.height : nil, alignment: .top)
                .offset(x: wingOffset)
                // Opening and closing animate from the view model; here only the closed
                // notch's own reshaping as activities come and go
                .animation(NitMotion.morph, value: glyph)
                .animation(NitMotion.morph, value: wingOffset)
                .modifier(Interactions(content: self))
            if vm.chinHeight > 0 {
                // Fills down to the menu bar's edge so the pointer doesn't fall into a gap
                Color.black.opacity(0.01).frame(width: chinWidth, height: vm.chinHeight)
            }
        }
        .padding(.bottom, 8)
        .frame(maxWidth: windowSize.width, maxHeight: windowSize.height, alignment: .top)
        // Not .compositingGroup(): flattened, the notch leaves Liquid Glass nothing live to sample
        .scaleEffect(pull == 0 ? 1 : max(0.6, 1 + pull * 0.01), anchor: .top)
        .background(closedDropCatcher)
        .environment(\.notchNamespace, albumArtNamespace)
        .preferredColorScheme(.dark)
        .onChange(of: vm.anyDropZoneTargeting) { _, targeted in dropTargetingChanged(targeted) }
        // Opening the notch from the Christmas tree sends the sleigh
        .onChange(of: glyph) { _, new in
            if new != nil || vm.notchState == .closed { lastClosedGlyph = new }
        }
        .onChange(of: vm.notchState) { _, state in
            if state == .open, lastClosedGlyph == .christmas, festive { FestiveCenter.shared.sendSleigh() }
        }
        .onReceive(FestiveCenter.shared.$sleigh) { request in
            // From Settings: open the notch on the screen being used
            guard let request, request.opens, festive, vm.notchState == .closed,
                  vm.screenUUID == NSScreen.main?.displayUUID else { return }
            vm.open()
        }
    }

    // MARK: - The shape

    private var notch: some View {
        let open = isOpen
        let scaled = open && Defaults[.cornerRadiusScaling]
        let top = scaled ? cornerRadiusInsets.opened.top : cornerRadiusInsets.closed.top
        let bottom = scaled ? cornerRadiusInsets.opened.bottom : cornerRadiusInsets.closed.bottom
        return contents
            .padding(.horizontal, open ? (scaled ? cornerRadiusInsets.opened.top : cornerRadiusInsets.opened.bottom)
                                       : cornerRadiusInsets.closed.bottom)
            .padding([.horizontal, .bottom], open ? 12 : 0)
            .background {
                ZStack {
                    CoverWash()
                    if festive && open { SnowGlobe().transition(.opacity) }
                }
            }
            .overlay {
                if festive && open { SleighFlight() }
            }
            // The snow moves out of the pointer's way
            .onContinuousHover { phase in
                guard festive && open else { return }
                if case .active(let location) = phase { SnowPointer.shared.location = location }
                else { SnowPointer.shared.location = nil }
            }
            .clipShape(NotchShape(topCornerRadius: top, bottomCornerRadius: bottom, floating: vm.notchKind == .pill))
            .overlay {
                // Glass catches the light along its edge (where there's glass to catch it)
                if material != .solid && (open || vm.notchKind != .hardwareNotch) {
                    GlassRim(shape: NotchShape(topCornerRadius: top, bottomCornerRadius: bottom, floating: vm.notchKind == .pill))
                        .transition(.opacity)
                }
            }
            .overlay(alignment: .top) {
                // Seals a notch to the screen's edge; a pill floats free
                if vm.notchKind != .pill {
                    Color.black.frame(height: 1).padding(.horizontal, top)
                }
            }
            .overlay(alignment: .bottom) {
                // A garland hanging from the closed notch, with snow resting on its edge
                if festive && !open && vm.effectiveClosedNotchHeight > 0 {
                    ZStack(alignment: .top) {
                        Garland(mood: garlandMood, colors: garlandColors)
                            .padding(.horizontal, bottom - 2)
                            .padding(.top, 1)
                        SnowCap()
                            .fill(NitTheme.moon.opacity(0.9))
                            .frame(height: 3)
                            .padding(.horizontal, bottom - 1)
                    }
                    .frame(height: Garland.height + 2, alignment: .top)
                    .offset(y: Garland.height + 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
                }
            }
            .overlay(alignment: .bottom) {
                if festive && !open {
                    Confetti()
                        .frame(width: 340, height: 150)
                        .offset(y: 150)
                }
            }
            // Only the open notch casts a shadow; on the closed one it smudged the menu bar
            .shadow(color: open && Defaults[.enableShadow] ? .black.opacity(0.45) : .clear, radius: 12, y: 4)
            .padding(.bottom, vm.effectiveClosedNotchHeight == 0 ? 10 : 0)
            // A pill floats just below the top of the screen, around the camera
            .padding(.top, vm.notchKind == .pill ? NotchGeometry.pillInset : 0)
    }

    private var contents: some View {
        VStack(alignment: .leading) {
            topRow
                // A level peek (volume…) in the closed notch takes its own width
                .fixedSize(horizontal: coordinator.sneakPeek.show && coordinator.sneakPeek.type != .music && !isOpen,
                           vertical: coordinator.sneakPeek.show && coordinator.sneakPeek.type != .music && !isOpen)
                .zIndex(2)
            if isOpen {
                page
                    // Each layer reveals itself in order (notchReveal) while the cover travels;
                    // the panel as a whole only fades on the way out
                    .transition(NitMotion.openContentTransition)
                    .zIndex(1)
                    .opacity(pullFade)
            }
        }
        .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data],
                delegate: DropHoverDelegate(isTargeted: $vm.generalDropTargeting))
    }

    /// The glyph row (closed), or the header (open), or the welcome animation.
    @ViewBuilder
    private var topRow: some View {
        if coordinator.helloAnimationRunning {
            VStack {
                Spacer()
                HelloAnimation { vm.closeHello() }
                    .frame(width: vm.closedNotchSize.width, height: 80)
                    .padding(.top, 40)
                Spacer()
            }
        } else if let glyph {
            LivingGlyphView(kind: glyph)
            under(glyph)
        } else if showsRestingRecord {
            restingRecord
        } else if isOpen {
            NotchHeader()
                .frame(height: max(24, vm.effectiveClosedNotchHeight))
                .notchReveal(.controls)
                .opacity(pullFade)
        } else {
            Color.clear.frame(width: vm.closedNotchSize.width - 20, height: vm.effectiveClosedNotchHeight)
        }
    }

    /// Under the glyph row: a peek while hovering (or an alert that wants attention), or lyrics.
    @ViewBuilder
    private func under(_ glyph: GlyphKind) -> some View {
        let width = LivingGlyphView.rowWidth(for: glyph, vm: vm) - 16
        if (vm.isPeeking && PeekRow.supports(glyph)) || PeekRow.demandsAttention(glyph) {
            PeekRow(kind: glyph)
                .frame(width: max(width + 16, 260) - 16)
                .padding(.horizontal, 8)
                .padding(.bottom, 6)
                .transition(.opacity.combined(with: .move(edge: .top)))
        } else if showsLyricsBand {
            ClosedLyricsLine(size: 12)
                .frame(width: width, height: ClosedLyricsLine.bandHeight)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    /// The open notch's page: the paywall or a call check if they're up, else the tab.
    @ViewBuilder
    private var page: some View {
        if licence.isLocked {
            PaywallCard().notchReveal(.text).transition(.opacity)
        } else if callCheck.meeting != nil {
            CallCheckView().notchReveal(.text).transition(.opacity)
        } else {
            switch coordinator.currentView {
            case .home:
                NotchHomeView(albumArtNamespace: albumArtNamespace).transition(.opacity)
            case .shelf:
                ShelfView().notchReveal(.text).transition(.opacity)
            case .calendar:
                CalendarView()
                    .onHover { vm.isHoveringCalendar = $0 }
                    .onDisappear { vm.isHoveringCalendar = false }
                    .notchReveal(.text)
                    .transition(.opacity)
            }
        }
    }

    // MARK: - Resting record

    /// Nothing playing and nothing to show: a record rests beside the notch (if chosen).
    private var showsRestingRecord: Bool {
        !coordinator.expandingView.show && !isOpen && !music.isPlaying && music.isPlayerIdle
            && Defaults[.showNotHumanFace] && !vm.hideOnClosed
    }

    private var restingRecord: some View {
        let side = max(0, vm.effectiveClosedNotchHeight - 12)
        return HStack {
            Color.clear.frame(width: side, height: side)
            Color.black.frame(width: vm.closedNotchSize.width - 20)
            RestingRecord().frame(width: side, height: side)
        }
        .frame(height: vm.effectiveClosedNotchHeight)
    }

    // MARK: - Geometry

    /// The lyric band under the notch: chosen, or the fallback when a wing has no room.
    private var showsLyricsBand: Bool {
        guard glyph == .nowPlaying, music.showsClosedLyrics else { return false }
        switch Defaults[.closedLyrics] {
        case .under: return true
        case .left, .right: return ClosedLyricsModel.shared.wingWidth(screenUUID: vm.screenUUID) == nil
        case .off: return false
        }
    }

    /// Uneven wings (a glyph left, text right) would centre the whole row and push the black
    /// middle off the camera; shifting by half the difference keeps it over the camera.
    private var wingOffset: CGFloat {
        guard !isOpen, let glyph else { return 0 }
        let wings = LivingGlyphView.wingWidths(for: glyph, height: glyphHeight, screenUUID: vm.screenUUID)
        return (wings.right - wings.left) / 2
    }

    private var chinWidth: CGFloat {
        if let glyph {
            let wings = LivingGlyphView.wingWidths(for: glyph, height: glyphHeight, screenUUID: vm.screenUUID)
            return vm.closedNotchSize.width + wings.left + wings.right + 20
        }
        return vm.closedNotchSize.width + (showsRestingRecord ? 2 * max(0, vm.effectiveClosedNotchHeight - 12) + 20 : 0)
    }

    /// Content fades a little while being pushed closed or pulled open.
    private var pullFade: Double { pull == 0 ? 1 : 1 - min(abs(pull) * 0.1, 0.3) }

    // MARK: - Opening and closing

    fileprivate func hoverChanged(_ hovering: Bool) {
        guard !coordinator.helloAnimationRunning else { return }
        hoverTask?.cancel()
        if hovering {
            withAnimation(NitTheme.openSpring) { isHovering = true }
            guard !isOpen else { return }
            if Defaults[.enableHaptics] { haptic.toggle() }
            guard !coordinator.sneakPeek.show else { return }
            // On a Mac with its own Dynamic Island, don't open over Spotlight or Siri
            if vm.notchKind == .pill, SystemIsland.isBusy() { return }
            if Defaults[.peekOnHover], !vm.isPeeking, let glyph, PeekRow.supports(glyph) {
                withAnimation(NitMotion.morph) { vm.isPeeking = true }
                Metrics.shared.count(.peeks)
            }
            guard Defaults[.openNotchOnHover] else { return }
            hoverTask = Task {
                try? await Task.sleep(for: .seconds(Defaults[.minimumHoverDuration]))
                guard !Task.isCancelled, !isOpen, isHovering, !coordinator.sneakPeek.show else { return }
                vm.open()
            }
        } else {
            hoverTask = Task {
                // A brief grace: crossing a gap between the notch and a popover isn't leaving
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                withAnimation(NitTheme.openSpring) { isHovering = false }
                if vm.isPeeking { withAnimation(NitMotion.morph) { vm.isPeeking = false } }
                guard isOpen else { return }
                vm.isBatteryPopoverActive ? closeWhenPointerLeavesPopover() : closeIfLeft()
            }
        }
    }

    /// Closes the open notch, unless the pointer is on it, a popover is up or a share is under way.
    private func closeIfLeft() {
        guard isOpen, !isHovering, !vm.isBatteryPopoverActive, !ShareCenter.shared.preventNotchClose else { return }
        vm.close()
    }

    /// The same, a moment later (after a share ends or a popover closes).
    fileprivate func closeSoon() {
        guard isOpen, !isHovering else { return }
        hoverTask?.cancel()
        hoverTask = Task {
            try? await Task.sleep(for: .milliseconds(100))
            if !Task.isCancelled { closeIfLeft() }
        }
    }

    /// A popover (battery, timer…) keeps the notch open while you use it. Once the pointer
    /// has been away from the notch and the popover for about a second, both close.
    private func closeWhenPointerLeavesPopover() {
        hoverTask?.cancel()
        hoverTask = Task {
            var away = 0
            while !Task.isCancelled, isOpen, vm.isBatteryPopoverActive {
                try? await Task.sleep(for: .milliseconds(400))
                let pointer = NSEvent.mouseLocation
                let overUs = NSApp.windows.contains { $0.isVisible && $0.frame.contains(pointer) }
                away = overUs || isHovering ? 0 : away + 1
                guard away >= 3 else { continue }
                vm.isBatteryPopoverActive = false
                if !ShareCenter.shared.preventNotchClose { vm.close() }
                return
            }
        }
    }

    fileprivate func tapped() {
        // An alert from an agent or a build jumps to it instead of opening the notch
        if !isOpen, PingCenter.shared.performAction() { return }
        vm.open()
    }

    fileprivate func stateChanged(_ state: NotchState) {
        if state == .closed, isHovering { withAnimation { isHovering = false } }
        if state == .closed { NitRuntime.shared.trimMemorySoon() }
        EscapeToClose.shared.set(active: state == .open, for: vm) { [weak vm] in
            guard let vm, !ShareCenter.shared.preventNotchClose else { return }
            vm.close()
        }
    }

    // MARK: - Pull to open, push to close

    fileprivate func pulledDown(_ distance: CGFloat, _ phase: NSEvent.Phase) {
        // ⌥ + scroll is the volume (MusicGestures), not opening
        guard !isOpen, !NSEvent.modifierFlags.contains(.option) else { return }
        let sensitivity = Defaults[.gestureSensitivity]
        withAnimation(NitTheme.openSpring) { pull = phase == .ended ? 0 : distance / sensitivity * 20 }
        guard phase != .ended, distance > sensitivity else { return }
        if Defaults[.enableHaptics] { haptic.toggle() }
        withAnimation(NitTheme.openSpring) { pull = 0 }
        vm.open()
    }

    fileprivate func pushedUp(_ distance: CGFloat, _ phase: NSEvent.Phase) {
        guard isOpen, !vm.isHoveringCalendar else { return }
        let sensitivity = Defaults[.gestureSensitivity]
        withAnimation(NitTheme.openSpring) { pull = phase == .ended ? 0 : -distance / sensitivity * 20 }
        guard distance > sensitivity else { return }
        withAnimation(NitTheme.openSpring) { isHovering = false }
        if !ShareCenter.shared.preventNotchClose {
            pull = 0
            vm.close()
        }
        if Defaults[.enableHaptics] { haptic.toggle() }
    }

    // MARK: - Drops

    /// While closed, the whole window catches drops into the Tray.
    @ViewBuilder
    private var closedDropCatcher: some View {
        if Defaults[.showShelf] && !isOpen {
            Color.clear
                .contentShape(Rectangle())
                .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: $vm.dragDetectorTargeting) { providers in
                    vm.dropEvent = true
                    ShelfStateViewModel.shared.load(providers)
                    return true
                }
        }
    }

    /// A drag arriving opens the notch on the Tray; leaving (without dropping) closes it again.
    private func dropTargetingChanged(_ targeted: Bool) {
        dropTask?.cancel()
        if targeted {
            if !isOpen {
                vm.open()
                coordinator.currentView = .shelf
            }
            return
        }
        dropTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            let dropped = vm.dropEvent
            vm.dropEvent = false
            // Dropped: stays open to show it. Still over the notch: stays open too
            if !dropped, !ShareCenter.shared.preventNotchClose, !isHovering { vm.close() }
        }
    }

    // MARK: - Interactions

    /// Hover, clicks, gestures and the events that close the notch, on the notch's shape.
    private struct Interactions: ViewModifier {
        let content: ContentView

        func body(content view: Content) -> some View {
            let vm = content.vm
            let slop: CGFloat = content.extendHoverArea && !content.isOpen ? 12 : 0
            view
                // "Bigger hover area": reacts a little beyond the edges. Padded for
                // hit-testing only; the negative padding undoes the layout
                .padding([.horizontal, .bottom], slop)
                .contentShape(Rectangle())
                .onHover { content.hoverChanged($0) }
                .onTapGesture { content.tapped() }
                .padding([.horizontal, .bottom], -slop)
                .modifier(MusicGestures())
                .panGestureIf(content.gesturesOn, direction: .down) { content.pulledDown($0, $1) }
                .panGestureIf(content.gesturesOn && content.closeGestureOn, direction: .up) { content.pushedUp($0, $1) }
                .onReceive(NotificationCenter.default.publisher(for: .sharingDidFinish)) { _ in content.closeSoon() }
                .onChange(of: vm.notchState) { _, state in content.stateChanged(state) }
                .onChange(of: vm.isBatteryPopoverActive) { _, active in if !active { content.closeSoon() } }
                .sensoryFeedback(.alignment, trigger: content.haptic)
                .contextMenu {
                    Button("Settings") {
                        DispatchQueue.main.async { SettingsWindowController.shared.showWindow() }
                    }
                    .keyboardShortcut(KeyEquivalent(","), modifiers: .command)
                }
        }
    }
}

private extension View {
    @ViewBuilder
    func panGestureIf(_ on: Bool, direction: PanDirection, action: @escaping (CGFloat, NSEvent.Phase) -> Void) -> some View {
        if on { panGesture(direction: direction, action: action) } else { self }
    }
}

/// Tracks a drag over the notch without taking the drop (the Tray's own views take it).
struct DropHoverDelegate: DropDelegate {
    @Binding var isTargeted: Bool

    func dropEntered(info: DropInfo) { isTargeted = true }
    func dropExited(info: DropInfo) { isTargeted = false }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .cancel) }
    func performDrop(info: DropInfo) -> Bool { false }
}
