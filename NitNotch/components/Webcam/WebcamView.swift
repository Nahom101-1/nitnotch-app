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
    @Default(.mirrorShape) private var shape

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
            .onTapGesture { Task { await webcamManager.toggle() } }
            .onDisappear { webcamManager.stopSession() }
            .accessibilityLabel(webcamManager.isSessionRunning ? "Turn the mirror off" : "Turn the mirror on")
            .accessibilityAddTraits(.isButton)
        }
        .aspectRatio(1, contentMode: .fit)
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
