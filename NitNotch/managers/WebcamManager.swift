//
//  WebcamManager.swift
//  NitNotch
//
//  The mirror: a live camera preview in the notch. The camera runs only while the mirror
//  is showing, and only a preview layer is attached (no frames are processed), so the
//  green light means exactly "the mirror is open".
//

// The session starts and stops on its own queue, as Apple documents; it predates Sendable
@preconcurrency import AVFoundation
import AppKit

@MainActor
final class WebcamManager: ObservableObject {
    static let shared = WebcamManager()

    @Published private(set) var previewLayer: AVCaptureVideoPreviewLayer?
    @Published private(set) var isSessionRunning = false
    @Published private(set) var authorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @Published private(set) var cameraAvailable = false
    /// How the picture is lit, while measuring (the pre-call check).
    @Published private(set) var light: LightReading?

    /// AVCaptureSession blocks while starting and stopping; keep that off the main thread.
    private let queue = DispatchQueue(label: "com.nahom101.nitnotch.camera", qos: .userInitiated)
    nonisolated(unsafe) private var session: AVCaptureSession?
    private var lightMeter: LightMeter?
    /// Stills for the lyric selfie; costs nothing until a photo is taken.
    private var photoOutput: AVCapturePhotoOutput?
    private var photoDelegate: PhotoDelegate?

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
        default:
            return await start()
        }
    }

    /// Starts the camera, asking for access if it hasn't been asked yet. False if it can't run.
    func start(measuringLight: Bool = false) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            break
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            authorizationStatus = granted ? .authorized : .denied
            guard granted else { return false }
        default:
            authorizationStatus = .denied
            if !measuringLight { Self.offerPrivacySettings() }
            return false
        }
        startSession(measuringLight: measuringLight)
        return cameraAvailable
    }

    func startSession(measuringLight: Bool = false) {
        guard session == nil, let device = Self.camera(),
              let input = try? AVCaptureDeviceInput(device: device) else { return }
        let session = AVCaptureSession()
        session.sessionPreset = .high
        guard session.canAddInput(input) else { return }
        session.addInput(input)
        let photos = AVCapturePhotoOutput()
        if session.canAddOutput(photos) {
            session.addOutput(photos)
            photoOutput = photos
        }
        if measuringLight {
            // Small frames, a few a second: enough to judge the light, cheap to look at
            let meter = LightMeter { [weak self] reading in
                Task { @MainActor in self?.light = reading }
            }
            let output = AVCaptureVideoDataOutput()
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                                    kCVPixelBufferWidthKey as String: 160, kCVPixelBufferHeightKey as String: 120]
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(meter, queue: meter.queue)
            if session.canAddOutput(output) {
                session.addOutput(output)
                lightMeter = meter
            }
        }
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
        lightMeter = nil
        light = nil
        photoOutput = nil
        guard let session else { return }
        self.session = nil
        queue.async { session.stopRunning() }
        previewLayer = nil
    }

    /// A still from the running camera, as the sensor sees it (not mirrored).
    func capturePhoto() async -> CGImage? {
        guard isSessionRunning, let photoOutput else { return nil }
        return await withCheckedContinuation { continuation in
            let delegate = PhotoDelegate { image in continuation.resume(returning: image) }
            photoDelegate = delegate
            photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: delegate)
        }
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

private final class PhotoDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    private var done: ((CGImage?) -> Void)?

    init(done: @escaping (CGImage?) -> Void) {
        self.done = done
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        done?(error == nil ? photo.cgImageRepresentation() : nil)
        done = nil
    }
}

// MARK: - Light

/// Average brightness in the middle of the picture (where a face is) and around the edges.
struct LightReading: Equatable {
    /// 0…1.
    var center: Double
    var edges: Double

    enum Verdict: Equatable { case good, dark, backlit }

    var verdict: Verdict {
        if center < 0.28 { return .dark }
        if edges - center > 0.22 { return .backlit }
        return .good
    }
}

/// Reads the brightness (luma) plane of camera frames, twice a second.
private final class LightMeter: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let queue = DispatchQueue(label: "com.nahom101.nitnotch.lightmeter", qos: .utility)
    private let report: (LightReading) -> Void
    private var lastReport = Date.distantPast

    init(report: @escaping (LightReading) -> Void) {
        self.report = report
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = Date()
        guard now.timeIntervalSince(lastReport) >= 0.5, let buffer = CMSampleBufferGetImageBuffer(sample) else { return }
        lastReport = now
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else { return }
        let width = CVPixelBufferGetWidthOfPlane(buffer, 0)
        let height = CVPixelBufferGetHeightOfPlane(buffer, 0)
        let stride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        let pixels = base.assumingMemoryBound(to: UInt8.self)
        var center = (sum: 0, count: 0), edges = (sum: 0, count: 0)
        for y in Swift.stride(from: 0, to: height, by: 4) {
            for x in Swift.stride(from: 0, to: width, by: 4) {
                let luma = Int(pixels[y * stride + x])
                let inMiddle = x > width / 4 && x < width * 3 / 4 && y > height / 5 && y < height * 4 / 5
                if inMiddle { center.sum += luma; center.count += 1 } else { edges.sum += luma; edges.count += 1 }
            }
        }
        guard center.count > 0, edges.count > 0 else { return }
        report(LightReading(center: Double(center.sum) / Double(center.count) / 255,
                            edges: Double(edges.sum) / Double(edges.count) / 255))
    }
}

