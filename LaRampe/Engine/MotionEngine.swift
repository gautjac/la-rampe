import Foundation
import Observation
import SwiftUI

/// The motion-control desk's brain. Holds the working move (START pose, END pose, frame count,
/// easing), tracks which frame we're on, and executes step-per-frame: move the rig to the next
/// interpolated pose, wait for it to settle, and signal "ready to capture." Also runs a
/// continuous dry-run preview of the whole move.
///
/// It drives **both** paths: on a live DockKit stand it commands absolute orientation; on the
/// simulated path it animates `livePose` on screen so the app is fully demoable without hardware.
/// The frame math itself lives in `CameraMove` (pure, unit-tested); this class is orchestration.
@MainActor
@Observable
final class MotionEngine {

    // MARK: - The working move

    var moveName: String = "Nouveau mouvement"
    /// The START keyframe (captured from the current live pose).
    private(set) var start: RigPose = .neutral
    /// The END keyframe.
    private(set) var end: RigPose = RigPose(pan: -0.15, tilt: 0.10, zoom: 1.8)
    var frameCount: Int = 24
    var easing: Easing = .easeInOut
    var settleSeconds: Double = 0.4

    /// True once a START pose has been explicitly captured (vs. the default).
    private(set) var startCaptured = false
    private(set) var endCaptured = true

    /// The current frame index (0-based). -1 means "not started" (at pose the user is jogging).
    private(set) var currentFrame: Int = -1

    /// The live pose: on the simulated path this is what the on-screen rig shows and what a
    /// captured START pose reads from; on a live stand it mirrors the last commanded pose.
    var livePose: RigPose = .neutral

    /// Whether a dry-run or a settle is currently in flight (disables conflicting actions).
    private(set) var isBusy = false
    /// True while the async settle timer after a step is running.
    private(set) var isSettling = false
    /// Progress 0…1 of a running dry-run, for the desk's scrub bar.
    private(set) var dryRunProgress: Double = 0

    private let dock: DockController
    private var dryRunTask: Task<Void, Never>?

    init(dock: DockController) {
        self.dock = dock
    }

    // MARK: - Derived

    /// The move assembled from the current desk state.
    var move: CameraMove {
        CameraMove(
            name: moveName,
            start: start,
            end: end,
            frameCount: frameCount,
            easing: easing,
            settleSeconds: settleSeconds
        )
    }

    var isRunning: Bool { currentFrame >= 0 }
    var isAtEnd: Bool { currentFrame >= frameCount - 1 }
    var framesRemaining: Int { max(0, frameCount - 1 - max(0, currentFrame)) }

    /// Per-frame pan/tilt micro-step magnitude in degrees at the current frame (for the readout).
    var currentStepDegrees: (pan: Double, tilt: Double) {
        let deltas = move.frameDeltas()
        let idx = max(0, min(currentFrame, deltas.count - 1))
        guard deltas.indices.contains(idx) else { return (0, 0) }
        let d = deltas[idx]
        return (pan: d.pan * 180 / .pi, tilt: d.tilt * 180 / .pi)
    }

    // MARK: - Jogging the live pose (manual desk control)

    /// Nudge the live pose. `fine` = a small step; coarse = a big one. Clamped to soft limits,
    /// and forwarded to the stand when one is live.
    func jog(panDelta: Double = 0, tiltDelta: Double = 0, zoomDelta: Double = 0) {
        var p = livePose
        p.pan += panDelta
        p.tilt += tiltDelta
        p.zoom += zoomDelta
        p.clamp()
        livePose = p
        if dock.connection.isLive {
            dock.nudge(panDelta: panDelta, tiltDelta: tiltDelta)
        }
    }

    /// Set the live pose absolutely (e.g. from a 2-axis jog pad drag).
    func setLivePose(_ pose: RigPose) {
        livePose = pose.clamped()
    }

    // MARK: - Keyframing

    /// Capture the current live pose as the START keyframe.
    func captureStart() {
        start = livePose
        startCaptured = true
        currentFrame = -1
    }

    /// Capture the current live pose as the END keyframe.
    func captureEnd() {
        end = livePose
        endCaptured = true
        currentFrame = -1
    }

    /// Load a saved move onto the desk for editing / running.
    func load(_ m: CameraMove) {
        moveName = m.name
        start = m.start
        end = m.end
        frameCount = m.frameCount
        easing = m.easing
        settleSeconds = m.settleSeconds
        startCaptured = true
        endCaptured = true
        currentFrame = -1
        livePose = m.start
    }

    /// Swap start↔end on the desk.
    func reverseOnDesk() {
        swap(&start, &end)
        currentFrame = -1
        livePose = start
    }

    /// Mirror pan left↔right on the desk.
    func mirrorOnDesk() {
        start = RigPose(pan: -start.pan, tilt: start.tilt, zoom: start.zoom).clamped()
        end = RigPose(pan: -end.pan, tilt: end.tilt, zoom: end.zoom).clamped()
        currentFrame = -1
        livePose = start
    }

    // MARK: - Step-per-frame execution

    /// Go to the START pose (frame 0) and settle — the position you take the first exposure from.
    func goToStart() async {
        cancelDryRun()
        currentFrame = 0
        await moveTo(pose: move.pose(atFrame: 0), duration: max(settleSeconds, 0.5))
    }

    /// Advance one captured frame: move the rig to the next interpolated pose and settle,
    /// ready for a capture. No-op once at the end.
    func advanceFrame() async {
        cancelDryRun()
        if currentFrame < 0 { currentFrame = 0 } else if !isAtEnd { currentFrame += 1 }
        let pose = move.pose(atFrame: currentFrame)
        // Give the rig one micro-step's worth of travel, then settle.
        await moveTo(pose: pose, duration: max(0.2, settleSeconds))
    }

    /// Step back one captured frame (undo an over-advance before capturing).
    func retreatFrame() async {
        cancelDryRun()
        guard currentFrame > 0 else { currentFrame = 0; await goToStart(); return }
        currentFrame -= 1
        await moveTo(pose: move.pose(atFrame: currentFrame), duration: max(0.2, settleSeconds))
    }

    /// Return the rig to the START pose (the safety "home" button).
    func home() async {
        cancelDryRun()
        currentFrame = -1
        await moveTo(pose: start, duration: max(settleSeconds, 0.6))
    }

    /// Move the live pose + real stand to a pose, then run the settle delay.
    private func moveTo(pose: RigPose, duration: Double) async {
        isBusy = true
        defer { isBusy = false }
        // Command the real stand (no-op when simulated).
        await dock.command(pose: pose, duration: duration)
        // Animate the on-screen simulated rig regardless, so the desk always shows the pose.
        withAnimation(.easeInOut(duration: duration)) { livePose = pose }
        // Settle: let the head stop vibrating before a capture.
        isSettling = true
        try? await Task.sleep(nanoseconds: UInt64(max(0, settleSeconds) * 1_000_000_000))
        isSettling = false
    }

    // MARK: - Dry-run (preview the whole move)

    /// Play the entire move continuously as a preview (no per-frame captures). Animates the
    /// live pose through every frame; on a live stand it commands each pose too.
    func startDryRun() {
        cancelDryRun()
        let m = move
        let perFrame = max(0.03, min(0.12, 2.5 / Double(max(1, m.frameCount))))
        dryRunTask = Task { @MainActor [weak self] in
            guard let self else { return }
            self.isBusy = true
            self.dryRunProgress = 0
            self.currentFrame = 0
            let frames = m.frameCount
            for i in 0..<frames {
                if Task.isCancelled { break }
                let pose = m.pose(atFrame: i)
                self.currentFrame = i
                if self.dock.connection.isLive {
                    await self.dock.command(pose: pose, duration: perFrame)
                }
                withAnimation(.linear(duration: perFrame)) { self.livePose = pose }
                self.dryRunProgress = Double(i) / Double(max(1, frames - 1))
                try? await Task.sleep(nanoseconds: UInt64(perFrame * 1_000_000_000))
            }
            self.dryRunProgress = Task.isCancelled ? self.dryRunProgress : 1
            self.isBusy = false
        }
    }

    func cancelDryRun() {
        dryRunTask?.cancel()
        dryRunTask = nil
        if isBusy && !isSettling { isBusy = false }
    }

    /// Reset the desk run state (keeps keyframes).
    func resetRun() {
        cancelDryRun()
        currentFrame = -1
        dryRunProgress = 0
    }
}
