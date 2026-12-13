//
//  WebcamManager.swift
//  NitNotch
//
//  The mirror: a live camera preview in the notch. The camera runs only while the mirror
//  is showing, and only a preview layer is attached (no frames are processed), so the
//  green light means exactly "the mirror is open".
//

import AVFoundation
import AppKit

@MainActor
final class WebcamManager: ObservableObject {
    static let shared = WebcamManager()

    @Published private(set) var previewLayer: AVCaptureVideoPreviewLayer?
    @Published private(set) var isSessionRunning = false
    @Published private(set) var authorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @Published private(set) var cameraAvailable = false

    /// AVCaptureSession blocks while starting and stopping; keep that off the main thread.
    private let queue = DispatchQueue(label: "com.nahom101.nitnotch.camera", qos: .userInitiated)
    nonisolated(unsafe) private var session: AVCaptureSession?

    private init() {
        refreshAvailability()
        for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshAvailability() }
            }
        }
    }

    private static func camera() -> AVCaptureDevice? {
        // An external camera first, if one is plugged in
        AVCaptureDevice.DiscoverySession(deviceTypes: [.external, .builtInWideAngleCamera],
                                         mediaType: .video, position: .unspecified).devices.first
    }

    private func refreshAvailability() {
        cameraAvailable = Self.camera() != nil
        if !cameraAvailable && isSessionRunning { stopSession() }
    }

    /// Starts or stops the mirror, asking for camera access the first time.
    /// Returns whether the mirror is now on.
    @discardableResult
    func toggle() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            if isSessionRunning {
                stopSession()
                return false
            }
            startSession()
            return cameraAvailable
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            authorizationStatus = granted ? .authorized : .denied
            if granted { startSession() }
            return granted && cameraAvailable
        default:
            authorizationStatus = .denied
            Self.offerPrivacySettings()
            return false
        }
    }

    func startSession() {
        guard session == nil, let device = Self.camera(),
              let input = try? AVCaptureDeviceInput(device: device) else { return }
        let session = AVCaptureSession()
        session.sessionPreset = .high
        guard session.canAddInput(input) else { return }
        session.addInput(input)
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        self.session = session
        previewLayer = layer
        queue.async { [weak self] in
            session.startRunning()
            let running = session.isRunning
            Task { @MainActor in self?.isSessionRunning = running }
        }
    }

    func stopSession() {
        isSessionRunning = false
        guard let session else { return }
        self.session = nil
        queue.async { session.stopRunning() }
        previewLayer = nil
    }

    private static func offerPrivacySettings() {
        let alert = NSAlert()
        alert.messageText = "Camera access is off"
        alert.informativeText = "To use the mirror, allow NitNotch in System Settings → Privacy & Security → Camera."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }
}
