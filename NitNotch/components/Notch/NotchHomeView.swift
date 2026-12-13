//
//  NotchHomeView.swift
//  NitNotch
//
//  The open notch's music tab: the player, and the mirror beside it when it's on.
//

import Defaults
import SwiftUI

struct NotchHomeView: View {
    @EnvironmentObject var vm: NotchViewModel
    @ObservedObject private var camera = WebcamManager.shared
    @ObservedObject private var coordinator = NotchCoordinator.shared
    @Default(.showMirror) private var showMirror
    let albumArtNamespace: Namespace.ID

    private var showsMirror: Bool { showMirror && camera.cameraAvailable && vm.isCameraExpanded }

    var body: some View {
        if !coordinator.helloAnimationRunning {
            HStack(alignment: .top, spacing: 15) {
                VinylBloomPlayer(albumArtNamespace: albumArtNamespace)
                if showsMirror {
                    CameraPreviewView(webcamManager: camera, selfie: true)
                        .scaledToFit()
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .animation(NitMotion.quick, value: showsMirror)
        }
    }
}

/// The player's volume button: a speaker that opens a small slider for the music app's volume.
struct VolumeControlView: View {
    @ObservedObject private var music = MusicManager.shared
    @State private var level = 0.5
    @State private var open = false
    @State private var dragging = false
    @State private var lastSent = Date.distantPast

    var body: some View {
        HStack(spacing: 4) {
            Button {
                withAnimation(NitMotion.quick) { open.toggle() }
            } label: {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(music.ink.primaryText)
                    .opacity(music.volumeControlSupported ? 1 : 0.35)
                    .frame(width: 24)
            }
            .buttonStyle(.plain)
            .disabled(!music.volumeControlSupported)
            .help(music.volumeControlSupported ? "Volume" : "This app doesn't share its volume")

            if open && music.volumeControlSupported {
                LevelSlider(value: $level, dragging: $dragging, fill: music.ink.primaryText, track: music.ink.surface) { value, done in
                    // Live while dragging, a few times a second; always the final value
                    let now = Date()
                    guard done || now.timeIntervalSince(lastSent) > 0.1 else { return }
                    lastSent = now
                    music.setVolume(to: value)
                }
                .frame(width: 48, height: 10)
                .transition(.opacity)
            }
        }
        .clipped()
        .onReceive(music.$volume) { if !dragging { level = $0 } }
        .onChange(of: music.volumeControlSupported) { _, supported in
            if !supported { withAnimation(NitMotion.quick) { open = false } }
        }
        .onChange(of: open) { _, isOpen in
            if isOpen { Task { await music.syncVolumeFromActiveApp() } }
        }
    }

    private var icon: String {
        guard music.volumeControlSupported else { return "speaker.slash" }
        switch level {
        case 0: return "speaker.slash.fill"
        case ..<0.33: return "speaker.1.fill"
        case ..<0.66: return "speaker.2.fill"
        default: return "speaker.3.fill"
        }
    }
}

/// A thin 0…1 slider that thickens while dragged. `changed` gets the value and whether the
/// drag has ended.
struct LevelSlider: View {
    @Binding var value: Double
    @Binding var dragging: Bool
    var fill: Color = .white
    var track: Color = .white.opacity(0.15)
    var changed: (Double, Bool) -> Void

    var body: some View {
        GeometryReader { geo in
            let thickness: CGFloat = dragging ? 6 : 4
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill).frame(width: geo.size.width * min(max(value, 0), 1))
            }
            .frame(height: thickness)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        dragging = true
                        value = min(max(drag.location.x / max(geo.size.width, 1), 0), 1)
                        changed(value, false)
                    }
                    .onEnded { _ in
                        dragging = false
                        changed(value, true)
                    }
            )
            .animation(NitMotion.quick, value: dragging)
        }
        .accessibilityElement()
        .accessibilityLabel("Volume")
        .accessibilityValue("\(Int(value * 100)) percent")
        .accessibilityAdjustableAction { direction in
            value = min(max(value + (direction == .increment ? 0.1 : -0.1), 0), 1)
            changed(value, true)
        }
    }
}
