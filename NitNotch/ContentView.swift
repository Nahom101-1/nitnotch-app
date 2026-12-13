//
//  ContentView.swift
//  NitNotch
//
//  Created by Harsh Vardhan Goswami  on 02/08/24
//  Modified by Richard Kunkli on 24/08/2024.
//

import AVFoundation
import Combine
import Defaults
import KeyboardShortcuts
import SwiftUI
import SwiftUIIntrospect

@MainActor
struct ContentView: View {
    @EnvironmentObject var vm: NotchViewModel

    @ObservedObject var coordinator = NotchCoordinator.shared
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var glyphSources = GlyphSources.shared
    @ObservedObject var licence = LicenceStore.shared
    @ObservedObject var callCheck = CallCheck.shared
    @State private var hoverTask: Task<Void, Never>?
    @State private var isHovering: Bool = false
    @State private var anyDropDebounceTask: Task<Void, Never>?

    @State private var gestureProgress: CGFloat = .zero

    @State private var haptics: Bool = false

    @Namespace var albumArtNamespace

    @Default(.useMusicVisualizer) var useMusicVisualizer

    @Default(.showNotHumanFace) var showNotHumanFace

    // Shared interactive spring for movement/resizing to avoid conflicting animations
    private let animationSpring = NitTheme.openSpring

    @Default(.extendHoverArea) private var extendHoverArea

    /// Extra reach around the closed notch for the pointer.
    private var hoverSlop: CGFloat { extendHoverArea && vm.notchState == .closed ? 12 : 0 }

    private var topCornerRadius: CGFloat {
       ((vm.notchState == .open) && Defaults[.cornerRadiusScaling])
                ? cornerRadiusInsets.opened.top
                : cornerRadiusInsets.closed.top
    }

    private var currentNotchShape: NotchShape {
        NotchShape(
            topCornerRadius: topCornerRadius,
            bottomCornerRadius: ((vm.notchState == .open) && Defaults[.cornerRadiusScaling])
                ? cornerRadiusInsets.opened.bottom
                : cornerRadiusInsets.closed.bottom,
            floating: vm.notchKind == .pill
        )
    }

    private var computedChinWidth: CGFloat {
        var chinWidth: CGFloat = vm.closedNotchSize.width

        if let glyph = GlyphResolver.current(vm: vm) {
            let wings = LivingGlyphView.wingWidths(for: glyph, height: max(vm.effectiveClosedNotchHeight - 12, 14),
                                                   screenUUID: vm.screenUUID)
            chinWidth += wings.left + wings.right + 20
        } else if !coordinator.expandingView.show && vm.notchState == .closed
            && (!musicManager.isPlaying && musicManager.isPlayerIdle) && Defaults[.showNotHumanFace]
            && !vm.hideOnClosed
        {
            chinWidth += (2 * max(0, vm.effectiveClosedNotchHeight - 12) + 20)
        }

        return chinWidth
    }

    /// Uneven wings (a glyph left, text right) would centre the whole row and push the
    /// black middle off the camera housing; shifting by half the difference keeps it on it.
    private var wingOffset: CGFloat {
        guard vm.notchState == .closed, let glyph = GlyphResolver.current(vm: vm) else { return 0 }
        let wings = LivingGlyphView.wingWidths(for: glyph, height: max(vm.effectiveClosedNotchHeight - 12, 14),
                                               screenUUID: vm.screenUUID)
        return (wings.right - wings.left) / 2
    }

    /// The lyric band under the notch: chosen, or the fallback when a wing has no room.
    private var showsLyricsBand: Bool {
        guard GlyphResolver.current(vm: vm) == .nowPlaying, musicManager.showsClosedLyrics else { return false }
        switch Defaults[.closedLyrics] {
        case .under: return true
        case .left, .right: return ClosedLyricsModel.shared.wingWidth(screenUUID: vm.screenUUID) == nil
        case .off: return false
        }
    }

    var body: some View {
        // Calculate scale based on gesture progress only
        let gestureScale: CGFloat = {
            guard gestureProgress != 0 else { return 1.0 }
            let scaleFactor = 1.0 + gestureProgress * 0.01
            return max(0.6, scaleFactor)
        }()
        
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                let mainLayout = NotchLayout()
                    .frame(alignment: .top)
                    .padding(
                        .horizontal,
                        vm.notchState == .open
                        ? Defaults[.cornerRadiusScaling]
                        ? (cornerRadiusInsets.opened.top) : (cornerRadiusInsets.opened.bottom)
                        : cornerRadiusInsets.closed.bottom
                    )
                    .padding([.horizontal, .bottom], vm.notchState == .open ? 12 : 0)
                    .background { CoverWash() }
                    .clipShape(currentNotchShape)
                    .overlay(alignment: .top) {
                        // Seals a notch to the screen's edge; a pill floats free
                        if vm.notchKind != .pill {
                            Rectangle()
                                .fill(.black)
                                .frame(height: 1)
                                .padding(.horizontal, topCornerRadius)
                        }
                    }
                    // Only the open notch casts a shadow; on hover the closed one smudged the menu bar
                    .shadow(
                        color: (vm.notchState == .open && Defaults[.enableShadow]) ? .black.opacity(0.45) : .clear,
                        radius: 12, y: 4
                    )
                    .padding(
                        .bottom,
                        vm.effectiveClosedNotchHeight == 0 ? 10 : 0
                    )
                    // A pill floats just below the top of the screen, around the camera
                    .padding(.top, vm.notchKind == .pill ? NotchGeometry.pillInset : 0)
                
                mainLayout
                    // Top-aligned: centred, a panel shorter than the frame floated ~13 pt below
                    // the screen edge and the menu bar showed above it
                    .frame(height: vm.notchState == .open ? vm.notchSize.height : nil, alignment: .top)
                    .offset(x: wingOffset)
                    // Open and close animate from NotchViewModel; here only the closed notch's
                    // own reshaping (activities coming and going) is animated
                    .animation(NitMotion.morph, value: GlyphResolver.current(vm: vm))
                    .animation(NitMotion.morph, value: wingOffset)
                    // "Bigger hover area": the closed notch reacts a little beyond its edges.
                    // Padded for hit-testing only; the negative padding below undoes the layout
                    .padding([.horizontal, .bottom], hoverSlop)
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        handleHover(hovering)
                    }
                    .onTapGesture {
                        // A message from an agent or a build jumps to it instead of opening the notch
                        if vm.notchState == .closed, PingCenter.shared.performAction() { return }
                        doOpen()
                    }
                    .padding([.horizontal, .bottom], -hoverSlop)
                    .modifier(MusicGestures())
                    .conditionalModifier(Defaults[.enableGestures]) { view in
                        view
                            .panGesture(direction: .down) { translation, phase in
                                handleDownGesture(translation: translation, phase: phase)
                            }
                    }
                    .conditionalModifier(Defaults[.closeGestureEnabled] && Defaults[.enableGestures]) { view in
                        view
                            .panGesture(direction: .up) { translation, phase in
                                handleUpGesture(translation: translation, phase: phase)
                            }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .sharingDidFinish)) { _ in
                        if vm.notchState == .open && !isHovering && !vm.isBatteryPopoverActive {
                            hoverTask?.cancel()
                            hoverTask = Task {
                                try? await Task.sleep(for: .milliseconds(100))
                                guard !Task.isCancelled else { return }
                                await MainActor.run {
                                    if self.vm.notchState == .open && !self.isHovering && !self.vm.isBatteryPopoverActive && !SharingStateManager.shared.preventNotchClose {
                                        self.vm.close()
                                    }
                                }
                            }
                        }
                    }
                    .onChange(of: vm.notchState) { _, newState in
                        if newState == .closed && isHovering {
                            withAnimation {
                                isHovering = false
                            }
                        }
                        EscapeToClose.shared.set(active: newState == .open, for: vm) { [weak vm] in
                            guard let vm, !SharingStateManager.shared.preventNotchClose else { return }
                            vm.close()
                        }
                    }
                    .onChange(of: vm.isBatteryPopoverActive) {
                        if !vm.isBatteryPopoverActive && !isHovering && vm.notchState == .open && !SharingStateManager.shared.preventNotchClose {
                            hoverTask?.cancel()
                            hoverTask = Task {
                                try? await Task.sleep(for: .milliseconds(100))
                                guard !Task.isCancelled else { return }
                                await MainActor.run {
                                    if !self.vm.isBatteryPopoverActive && !self.isHovering && self.vm.notchState == .open && !SharingStateManager.shared.preventNotchClose {
                                        self.vm.close()
                                    }
                                }
                            }
                        }
                    }
                    .sensoryFeedback(.alignment, trigger: haptics)
                    .contextMenu {
                        Button("Settings") {
                            DispatchQueue.main.async {
                                SettingsWindowController.shared.showWindow()
                            }
                        }
                        .keyboardShortcut(KeyEquivalent(","), modifiers: .command)
                        //                    Button("Edit") { // Doesnt work....
                        //                        let dn = DynamicNotch(content: EditPanelView())
                        //                        dn.toggle()
                        //                    }
                        //                    .keyboardShortcut("E", modifiers: .command)
                    }
                if vm.chinHeight > 0 {
                    Rectangle()
                        .fill(Color.black.opacity(0.01))
                        .frame(width: computedChinWidth, height: vm.chinHeight)
                }
            }
        }
        .padding(.bottom, 8)
        .frame(maxWidth: windowSize.width, maxHeight: windowSize.height, alignment: .top)
        // No .compositingGroup() here: flattening the notch offscreen leaves Liquid Glass
        // nothing live to sample, so it drew as nothing
        .scaleEffect(
            x: gestureScale,
            y: gestureScale,
            anchor: .top
        )
        .background(dragDetector)
        .environment(\.notchNamespace, albumArtNamespace)
        .preferredColorScheme(.dark)
        .environmentObject(vm)
        .onChange(of: vm.anyDropZoneTargeting) { _, isTargeted in
            anyDropDebounceTask?.cancel()

            if isTargeted {
                if vm.notchState == .closed {
                    doOpen()
                    coordinator.currentView = .shelf
                }
                return
            }

            anyDropDebounceTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }

                if vm.dropEvent {
                    vm.dropEvent = false
                    return
                }

                vm.dropEvent = false
                // A drag that left the drop zone but is still over the notch keeps it open
                if !SharingStateManager.shared.preventNotchClose && !isHovering {
                    vm.close()
                }
            }
        }
    }

    @ViewBuilder
    func NotchLayout() -> some View {
        VStack(alignment: .leading) {
            VStack(alignment: .leading) {
                if coordinator.helloAnimationRunning {
                    Spacer()
                    HelloAnimation(onFinish: {
                        vm.closeHello()
                    }).frame(
                        width: getClosedNotchSize().width,
                        height: 80
                    )
                    .padding(.top, 40)
                    Spacer()
                } else {
                    if let glyph = GlyphResolver.current(vm: vm) {
                        LivingGlyphView(kind: glyph)
                        if (vm.isPeeking && PeekRow.supports(glyph)) || PeekRow.demandsAttention(glyph) {
                            // Hovering, or something worth saying: the notch grows a row
                            PeekRow(kind: glyph)
                                .frame(width: max(LivingGlyphView.rowWidth(for: glyph, vm: vm), 260) - 16)
                                .padding(.horizontal, 8)
                                .padding(.bottom, 6)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        } else if showsLyricsBand {
                            // Lyrics band under the camera; the notch shape grows to hold it
                            ClosedLyricsLine(size: 12)
                                .frame(width: LivingGlyphView.rowWidth(for: glyph, vm: vm) - 16,
                                       height: ClosedLyricsLine.bandHeight)
                                .padding(.horizontal, 8)
                                .padding(.bottom, 4)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                      } else if !coordinator.expandingView.show && vm.notchState == .closed && (!musicManager.isPlaying && musicManager.isPlayerIdle) && Defaults[.showNotHumanFace] && !vm.hideOnClosed  {
                          RestingRecordRow()
                       } else if vm.notchState == .open {
                           NotchHeader()
                               .frame(height: max(24, vm.effectiveClosedNotchHeight))
                               .notchReveal(.controls)
                               .opacity(gestureProgress != 0 ? 1.0 - min(abs(gestureProgress) * 0.1, 0.3) : 1.0)
                       } else {
                           Rectangle().fill(.clear).frame(width: vm.closedNotchSize.width - 20, height: vm.effectiveClosedNotchHeight)
                       }

                  }
              }
              .conditionalModifier(coordinator.sneakPeek.show && coordinator.sneakPeek.type != .music && vm.notchState == .closed) { view in
                  view
                      .fixedSize()
              }
              .zIndex(2)
            if vm.notchState == .open {
                VStack {
                    // Tabs crossfade in place; the panel itself doesn't move
                    if licence.isLocked {
                        PaywallCard()
                            .notchReveal(.text)
                            .transition(.opacity)
                    } else if callCheck.meeting != nil {
                        CallCheckView()
                            .notchReveal(.text)
                            .transition(.opacity)
                    } else {
                    switch coordinator.currentView {
                    case .home:
                        NotchHomeView(albumArtNamespace: albumArtNamespace)
                            .transition(.opacity)
                    case .shelf:
                        ShelfView()
                            .notchReveal(.text)
                            .transition(.opacity)
                    case .calendar:
                        CalendarView()
                            .onHover { vm.isHoveringCalendar = $0 }
                            .onDisappear { vm.isHoveringCalendar = false }
                            .notchReveal(.text)
                            .transition(.opacity)
                    }
                    }
                }
                // Each layer reveals itself in order (notchReveal) while the cover travels;
                // the panel as a whole only fades on the way out
                .transition(NitMotion.openContentTransition)
                .zIndex(1)
                .allowsHitTesting(vm.notchState == .open)
                .opacity(gestureProgress != 0 ? 1.0 - min(abs(gestureProgress) * 0.1, 0.3) : 1.0)
            }
        }
        .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], delegate: GeneralDropTargetDelegate(isTargeted: $vm.generalDropTargeting))
    }

    @ViewBuilder
    func RestingRecordRow() -> some View {
        HStack {
            HStack {
                Rectangle()
                    .fill(.clear)
                    .frame(
                        width: max(0, vm.effectiveClosedNotchHeight - 12),
                        height: max(0, vm.effectiveClosedNotchHeight - 12)
                    )
                Rectangle()
                    .fill(.black)
                    .frame(width: vm.closedNotchSize.width - 20)
                RestingRecord()
                    .frame(
                        width: max(0, vm.effectiveClosedNotchHeight - 12),
                        height: max(0, vm.effectiveClosedNotchHeight - 12)
                    )
            }
        }.frame(
            height: vm.effectiveClosedNotchHeight,
            alignment: .center
        )
    }

    @ViewBuilder
    var dragDetector: some View {
        if Defaults[.showShelf] && vm.notchState == .closed {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: $vm.dragDetectorTargeting) { providers in
            vm.dropEvent = true
            ShelfStateViewModel.shared.load(providers)
            return true
        }
        } else {
            EmptyView()
        }
    }

    private func doOpen() {
        vm.open()
    }

    // MARK: - Hover Management

    private func handleHover(_ hovering: Bool) {
        if coordinator.helloAnimationRunning { return }
        hoverTask?.cancel()
        
        if hovering {
            withAnimation(animationSpring) {
                isHovering = true
            }
            
            if vm.notchState == .closed && Defaults[.enableHaptics] {
                haptics.toggle()
            }

            guard vm.notchState == .closed, !coordinator.sneakPeek.show else { return }
            // On a Mac with its own Dynamic Island, don't open over Spotlight or Siri
            if vm.notchKind == .pill, SystemIsland.isBusy() { return }
            if Defaults[.peekOnHover], !vm.isPeeking, let glyph = GlyphResolver.current(vm: vm),
               PeekRow.supports(glyph) {
                withAnimation(NitMotion.morph) { vm.isPeeking = true }
                Metrics.shared.count(.peeks)
            }
            guard Defaults[.openNotchOnHover] else { return }
            
            hoverTask = Task {
                try? await Task.sleep(for: .seconds(Defaults[.minimumHoverDuration]))
                guard !Task.isCancelled else { return }
                
                await MainActor.run {
                    guard self.vm.notchState == .closed,
                          self.isHovering,
                          !self.coordinator.sneakPeek.show else { return }
                    
                    self.doOpen()
                }
            }
        } else {
            hoverTask = Task {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                
                await MainActor.run {
                    withAnimation(animationSpring) {
                        self.isHovering = false
                    }
                    if self.vm.isPeeking {
                        withAnimation(NitMotion.morph) { self.vm.isPeeking = false }
                    }
                    
                    if self.vm.notchState == .open && !self.vm.isBatteryPopoverActive && !SharingStateManager.shared.preventNotchClose {
                        self.vm.close()
                    } else if self.vm.notchState == .open && self.vm.isBatteryPopoverActive {
                        self.closeWhenPointerLeavesPopover()
                    }
                }
            }
        }
    }

    /// A popover (battery, timer, Today's soundtrack) keeps the notch open while you use it.
    /// Once the pointer has been away from both the notch and the popover for about a second,
    /// both close, as the notch would on its own.
    private func closeWhenPointerLeavesPopover() {
        hoverTask?.cancel()
        hoverTask = Task { @MainActor in
            var awayChecks = 0
            while !Task.isCancelled, vm.notchState == .open, vm.isBatteryPopoverActive {
                try? await Task.sleep(for: .milliseconds(400))
                let pointer = NSEvent.mouseLocation
                let overUs = NSApp.windows.contains { $0.isVisible && $0.frame.contains(pointer) }
                awayChecks = overUs || isHovering ? 0 : awayChecks + 1
                if awayChecks >= 3 {
                    vm.isBatteryPopoverActive = false
                    if !SharingStateManager.shared.preventNotchClose { vm.close() }
                    return
                }
            }
        }
    }

    // MARK: - Gesture Handling

    private func handleDownGesture(translation: CGFloat, phase: NSEvent.Phase) {
        // ⌥ + scroll is volume (MusicGestures), not open
        guard vm.notchState == .closed, !NSEvent.modifierFlags.contains(.option) else { return }

        if phase == .ended {
            withAnimation(animationSpring) { gestureProgress = .zero }
            return
        }

        withAnimation(animationSpring) {
            gestureProgress = (translation / Defaults[.gestureSensitivity]) * 20
        }

        if translation > Defaults[.gestureSensitivity] {
            if Defaults[.enableHaptics] {
                haptics.toggle()
            }
            withAnimation(animationSpring) {
                gestureProgress = .zero
            }
            doOpen()
        }
    }

    private func handleUpGesture(translation: CGFloat, phase: NSEvent.Phase) {
        guard vm.notchState == .open && !vm.isHoveringCalendar else { return }

        withAnimation(animationSpring) {
            gestureProgress = (translation / Defaults[.gestureSensitivity]) * -20
        }

        if phase == .ended {
            withAnimation(animationSpring) {
                gestureProgress = .zero
            }
        }

        if translation > Defaults[.gestureSensitivity] {
            withAnimation(animationSpring) {
                isHovering = false
            }
            if !SharingStateManager.shared.preventNotchClose { 
                gestureProgress = .zero
                vm.close()
            }

            if Defaults[.enableHaptics] {
                haptics.toggle()
            }
        }
    }
}

struct GeneralDropTargetDelegate: DropDelegate {
    @Binding var isTargeted: Bool

    func dropEntered(info: DropInfo) {
        isTargeted = true
    }

    func dropExited(info: DropInfo) {
        isTargeted = false
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        return DropProposal(operation: .cancel)
    }

    func performDrop(info: DropInfo) -> Bool {
        return false
    }
}

#Preview {
    let vm = NotchViewModel()
    vm.open()
    return ContentView()
        .environmentObject(vm)
        .frame(width: vm.notchSize.width, height: vm.notchSize.height)
}
