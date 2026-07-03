import AVFoundation
import Foundation
import Observation
import Photos
import UIKit

/// Owns the `AVCaptureSession` off the main actor. All session mutation is funnelled through one
/// private serial queue (Apple's documented pattern). Marked `@unchecked Sendable` because that
/// queue is the single point of synchronization; nothing here touches the main actor.
final class CaptureRig: NSObject, @unchecked Sendable {
    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "app.atelier.larampe.camera")
    private var configured = false
    /// Called on the main actor when a photo finishes (or fails). Bool = success.
    var onCaptureFinished: (@Sendable (Bool) -> Void)?

    /// Configure the session; returns whether a usable back camera was wired up.
    func configure() async -> Bool {
        if configured { return true }
        let ok: Bool = await withCheckedContinuation { cont in
            queue.async { [self] in
                session.beginConfiguration()
                session.sessionPreset = .photo
                var success = false
                defer { session.commitConfiguration(); cont.resume(returning: success) }
                guard
                    let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                    let input = try? AVCaptureDeviceInput(device: device),
                    session.canAddInput(input)
                else { return }
                session.addInput(input)
                if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
                success = true
            }
        }
        configured = ok
        return ok
    }

    var isConfigured: Bool { configured }

    func start() {
        guard configured else { return }
        queue.async { [self] in if !session.isRunning { session.startRunning() } }
    }

    func stop() {
        queue.async { [self] in if session.isRunning { session.stopRunning() } }
    }

    func capture() {
        guard configured else { return }
        queue.async { [self] in
            photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }
}

extension CaptureRig: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation() else {
            onCaptureFinished?(false); return
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges {
                let req = PHAssetCreationRequest.forAsset()
                req.addResource(with: .photo, data: data, options: nil)
            } completionHandler: { _, _ in }
        }
        onCaptureFinished?(true)
    }
}

/// Optional integrated capture, main-actor side: exposes observable UI state and forwards intent
/// to `CaptureRig`. Inert on the Simulator (reports `.unavailable`) so the motion-control desk
/// works with no camera.
@MainActor
@Observable
final class CameraService {

    enum State: Equatable {
        case idle
        case unavailable            // no camera (Simulator) or denied
        case ready
        case configuring
    }

    private(set) var state: State = .idle
    /// Number of frames captured in the current sequence, for the desk counter.
    private(set) var capturedCount = 0

    private let rig = CaptureRig()
    var session: AVCaptureSession { rig.session }

    init() {
        rig.onCaptureFinished = { [weak self] _ in
            Task { @MainActor in self?.capturedCount += 1 }
        }
    }

    /// Ask for camera permission and configure the session. Safe to call repeatedly.
    func prepare() async {
        #if targetEnvironment(simulator)
        state = .unavailable
        return
        #else
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .authorized:
            break
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            if !granted { state = .unavailable; return }
        default:
            state = .unavailable
            return
        }
        state = .configuring
        let ok = await rig.configure()
        state = ok ? .ready : .unavailable
        #endif
    }

    func start() { rig.start() }
    func stop() { rig.stop() }
    func resetCount() { capturedCount = 0 }

    /// Capture one still. On the Simulator / when unavailable, a no-op that still bumps the
    /// counter so the step-per-frame workflow stays demoable.
    func captureFrame() {
        guard state == .ready, rig.isConfigured else {
            capturedCount += 1
            return
        }
        rig.capture()
    }
}
