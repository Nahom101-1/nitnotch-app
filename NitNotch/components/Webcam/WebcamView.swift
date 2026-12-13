//
//  WebcamView.swift
//  NitNotch
//
//  The mirror tile: the live preview, flipped like a mirror, or a placeholder to tap.
//

import AVFoundation
import Defaults
import SwiftUI

struct CameraPreviewView: View {
    @ObservedObject var webcamManager: WebcamManager
    /// The lyric over the picture and a shutter for a lyric selfie (the notch's mirror).
    var selfie = false
    @Default(.mirrorShape) private var shape
    @ObservedObject private var shots = LyricSelfie.shared
    @ObservedObject private var music = MusicManager.shared
    @State private var hovering = false

    var body: some View {
        GeometryReader { geo in
            let side = geo.size.width
            let clip = RoundedRectangle(cornerRadius: shape == .rectangle ? 12 : side / 2, style: .continuous)
            ZStack {
                clip.fill(Color.white.opacity(0.06))
                if let layer = webcamManager.previewLayer {
                    PreviewLayer(layer: layer)
                        .scaleEffect(x: -1, y: 1)
                        .opacity(webcamManager.isSessionRunning ? 1 : 0)
                }
                if selfie && webcamManager.isSessionRunning {
                    selfieLayer(side: side)
                }
                if !webcamManager.isSessionRunning {
                    let denied = webcamManager.authorizationStatus == .denied
                    VStack(spacing: NitTheme.Space.s) {
                        Image(systemName: denied ? "exclamationmark.triangle" : "web.camera")
                            .font(.system(size: side / 3.5, weight: .light))
                            .foregroundStyle(NitTheme.dim)
                        Text(denied ? "No access" : "Mirror").nitLabel()
                    }
                }
            }
            .frame(width: side, height: side)
            .clipShape(clip)
            .contentShape(clip)
            .onTapGesture { if !shots.isBusy { Task { await webcamManager.toggle() } } }
            .onHover { hovering = $0 }
            .onDisappear { webcamManager.stopSession() }
            .accessibilityLabel(webcamManager.isSessionRunning ? "Turn the mirror off" : "Turn the mirror on")
            .accessibilityAddTraits(.isButton)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

extension CameraPreviewView {
    @ViewBuilder
    fileprivate func selfieLayer(side: CGFloat) -> some View {
        ZStack {
            // The line being sung, low on the picture like a caption
            if music.isMusicActive && !music.syncedLyrics.isEmpty {
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    Text(music.lyricLine(at: music.estimatedPlaybackPosition()))
                        .font(NitTheme.titleSerif(max(side / 11, 11)))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .shadow(color: .black.opacity(0.8), radius: 3)
                        .padding(.horizontal, side * 0.1)
                        .padding(.bottom, side * 0.2)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
            }
            if let n = shots.countdown {
                Text("\(n)")
                    .font(NitTheme.titleSerif(side / 2.4))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 6)
                    .id(n)
                    .transition(.scale(scale: 1.4).combined(with: .opacity))
            }
            if let notice = shots.notice {
                Text(notice)
                    .font(NitTheme.mono(10, medium: true))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Capsule().fill(.black.opacity(0.7)))
                    .foregroundStyle(.white)
                    .transition(.opacity)
            }
            Color.white.opacity(shots.flash ? 0.9 : 0).allowsHitTesting(false)
            if hovering && !shots.isBusy {
                Button { shots.shoot() } label: {
                    Circle()
                        .strokeBorder(.white, lineWidth: 2)
                        .background(Circle().fill(.white.opacity(0.85)).padding(4))
                        .frame(width: max(side / 6, 22), height: max(side / 6, 22))
                        .shadow(color: .black.opacity(0.4), radius: 3)
                }
                .buttonStyle(PressScaleButtonStyle())
                .help("Take a lyric selfie")
                .accessibilityLabel("Take a lyric selfie")
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, side * 0.05)
                .transition(.opacity)
            }
        }
        .animation(NitMotion.quick, value: hovering)
        .animation(NitMotion.quick, value: shots.countdown)
    }
}

private struct PreviewLayer: NSViewRepresentable {
    let layer: AVCaptureVideoPreviewLayer

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        if view.layer !== layer {
            view.layer = layer
        }
    }
}
