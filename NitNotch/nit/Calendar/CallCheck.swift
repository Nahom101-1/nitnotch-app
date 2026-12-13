//
//  CallCheck.swift
//  NitNotch
//
//  A last look before a video call. Clicking a meeting heads-up opens the notch on your
//  camera, says whether you're well lit (too dark, or a bright window behind you), and
//  offers Join. The camera runs only while this shows.
//

import Defaults
import SwiftUI

extension Defaults.Keys {
    static let checkCameraBeforeCalls = Key<Bool>("checkCameraBeforeCalls", default: true)
}

@MainActor
final class CallCheck: ObservableObject {
    static let shared = CallCheck()

    struct Meeting: Equatable {
        var title: String
        /// "in 4 min · Zoom".
        var detail: String?
        var url: URL
    }

    @Published private(set) var meeting: Meeting?

    /// On in settings, and there's a camera to check.
    var wanted: Bool { Defaults[.checkCameraBeforeCalls] && WebcamManager.shared.cameraAvailable }

    func begin(title: String, detail: String?, url: URL) {
        meeting = Meeting(title: title, detail: detail, url: url)
        Task { _ = await WebcamManager.shared.start(measuringLight: true) }
    }

    func join() {
        guard let meeting else { return }
        NSWorkspace.shared.open(meeting.url)
        Metrics.shared.count(.meetingsJoined)
        end()
    }

    #if DEBUG
    /// Shows the check without starting the camera, for tests and renders.
    func preview(title: String) {
        meeting = Meeting(title: title, detail: "in 4 min · Zoom", url: URL(string: "https://zoom.us/j/1")!)
    }
    #endif

    func end() {
        guard meeting != nil else { return }
        meeting = nil
        WebcamManager.shared.stopSession()
    }
}

struct CallCheckView: View {
    @EnvironmentObject private var vm: NotchViewModel
    @ObservedObject private var check = CallCheck.shared
    @ObservedObject private var camera = WebcamManager.shared

    var body: some View {
        HStack(alignment: .center, spacing: 18) {
            CameraPreviewView(webcamManager: camera)
                .frame(width: 128, height: 128)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Up next").nitLabel(NitTheme.sky)
                    Text(check.meeting?.title ?? "")
                        .font(NitTheme.titleSerif(22))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    if let detail = check.meeting?.detail {
                        Text(detail)
                            .font(NitTheme.mono(10))
                            .foregroundStyle(NitTheme.dim)
                    }
                }
                lightRow
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    Button {
                        check.join()
                        vm.close()
                    } label: {
                        Label("Join", systemImage: "video.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 18).padding(.vertical, 8)
                            .background(Capsule().fill(NitTheme.sky))
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    Button("Not now") {
                        check.end()
                        vm.close()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(NitTheme.dim)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.vertical, 6)
        .onDisappear { check.end() }
    }

    @ViewBuilder
    private var lightRow: some View {
        let (symbol, text, color): (String, String, Color) = {
            guard camera.isSessionRunning else {
                return camera.authorizationStatus == .denied
                    ? ("video.slash", "Camera access is off for NitNotch", NitTheme.dim)
                    : ("video", "Starting camera…", NitTheme.dim)
            }
            switch camera.light?.verdict {
            case .good: return ("sun.max.fill", "Good light", NitTheme.mint)
            case .dark: return ("moon.fill", "A bit dark. Face a window or turn on a light.", NitTheme.ember)
            case .backlit: return ("sun.haze.fill", "Bright behind you. Your face may look dark.", NitTheme.ember)
            case nil: return ("sun.min", "Checking your light…", NitTheme.dim)
            }
        }()
        Label(text, systemImage: symbol)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(color)
            .animation(NitMotion.quick, value: text)
    }
}
