import Foundation

/// A programmable, repeatable camera move for stop-motion: a START pose, an END pose, a
/// number of frames, and an easing curve. The whole point of La Rampe — instead of a $2k
/// motion-control head, you keyframe two poses, say "24 frames," and the rig micro-steps
/// once per captured frame across a buttery dolly/pan/tilt.
///
/// This type is **pure data + pure math**: it computes the exact pose for each frame, and
/// supports reverse and mirror. All of it is unit-tested without any hardware.
struct CameraMove: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    var start: RigPose
    var end: RigPose
    /// Number of captured frames in the sequence. A move of N frames has N poses
    /// (frame 1 … frame N), with frame 1 == start and frame N == end.
    var frameCount: Int
    var easing: Easing
    /// Seconds the rig is given to settle after each micro-step before a capture.
    var settleSeconds: Double
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        start: RigPose,
        end: RigPose,
        frameCount: Int = 24,
        easing: Easing = .easeInOut,
        settleSeconds: Double = 0.4,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.start = start.clamped()
        self.end = end.clamped()
        self.frameCount = max(2, frameCount)
        self.easing = easing
        self.settleSeconds = max(0, settleSeconds)
        self.createdAt = createdAt
    }

    // MARK: - Frame math (the star)

    /// Linear progress for frame index `i` (0-based) across `frameCount` frames.
    /// Frame 0 → 0.0, last frame → 1.0. Always a well-defined division because
    /// `frameCount` is clamped to ≥ 2 on init.
    func linearProgress(atFrame i: Int) -> Double {
        let n = max(2, frameCount)
        let clamped = min(max(i, 0), n - 1)
        return Double(clamped) / Double(n - 1)
    }

    /// The eased progress at frame `i` (0-based).
    func easedProgress(atFrame i: Int) -> Double {
        easing.apply(linearProgress(atFrame: i))
    }

    /// The interpolated, clamped pose the rig should hold for frame `i` (0-based).
    /// Frame 0 == `start`, frame `frameCount - 1` == `end`.
    func pose(atFrame i: Int) -> RigPose {
        start.lerp(to: end, t: easedProgress(atFrame: i)).clamped()
    }

    /// Every pose in the move, frame 1 … frame N. Handy for the preview timeline and tests.
    func poses() -> [RigPose] {
        (0..<max(2, frameCount)).map { pose(atFrame: $0) }
    }

    /// The per-frame pan/tilt delta between consecutive frames (radians), for a "micro-step
    /// size" readout in the desk UI. Element i is the step from frame i to frame i+1.
    func frameDeltas() -> [(pan: Double, tilt: Double, zoom: Double)] {
        let p = poses()
        guard p.count >= 2 else { return [] }
        return zip(p, p.dropFirst()).map { a, b in
            (pan: b.pan - a.pan, tilt: b.tilt - a.tilt, zoom: b.zoom - a.zoom)
        }
    }

    // MARK: - Transforms

    /// Swap start and end so the move runs backwards. The eased *shape* is preserved by the
    /// executor (progress still runs 0→1), so an ease-in dolly-in becomes an ease-in dolly-out
    /// unless the caller also flips the easing; we keep easing as-is and just swap the poses,
    /// which is the intuitive "play it the other way" for a keyframed A→B move.
    func reversed() -> CameraMove {
        var m = self
        m.start = end
        m.end = start
        m.name = Self.toggleSuffix(name, suffix: "↩")
        return m
    }

    /// Mirror the move left↔right: negate the pan of both poses. Tilt and zoom are unchanged.
    /// Turns a left-to-right pan into a right-to-left one — useful for matching a reverse shot.
    func mirrored() -> CameraMove {
        var m = self
        m.start = RigPose(pan: -start.pan, tilt: start.tilt, zoom: start.zoom).clamped()
        m.end = RigPose(pan: -end.pan, tilt: end.tilt, zoom: end.zoom).clamped()
        m.name = Self.toggleSuffix(name, suffix: "⇋")
        return m
    }

    /// Add or remove a one-character suffix so repeated reverse/mirror round-trips the name.
    private static func toggleSuffix(_ name: String, suffix: String) -> String {
        let tag = " \(suffix)"
        if name.hasSuffix(tag) {
            return String(name.dropLast(tag.count))
        }
        return name + tag
    }

    // MARK: - Convenience

    /// The total travel of the move (radians of pan + tilt), for sorting/summary.
    var travelMagnitude: Double {
        abs(end.pan - start.pan) + abs(end.tilt - start.tilt)
    }

    var summaryFR: String {
        let panDeg = (end.panDegrees - start.panDegrees)
        let tiltDeg = (end.tiltDegrees - start.tiltDegrees)
        let zoomΔ = end.zoom - start.zoom
        var parts: [String] = []
        if abs(panDeg) > 0.5 { parts.append(String(format: "pano %.0f°", panDeg)) }
        if abs(tiltDeg) > 0.5 { parts.append(String(format: "tilt %.0f°", tiltDeg)) }
        if abs(zoomΔ) > 0.01 { parts.append(String(format: "zoom ×%.2f→×%.2f", start.zoom, end.zoom)) }
        if parts.isEmpty { parts.append("pose fixe") }
        return parts.joined(separator: " · ") + " · \(frameCount) images"
    }
}

extension CameraMove {
    /// A ready-to-run demo move: a gentle right-to-left dolly with a slow push-in — the kind
    /// of thing you'd lay under a stop-motion reveal. Used to seed a fresh library.
    static func sampleReveal() -> CameraMove {
        CameraMove(
            name: "Révélation",
            start: RigPose(pan: 0.35, tilt: -0.05, zoom: 1.0),
            end: RigPose(pan: -0.15, tilt: 0.10, zoom: 1.8),
            frameCount: 24,
            easing: .easeInOut,
            settleSeconds: 0.4
        )
    }

    static func sampleParallax() -> CameraMove {
        CameraMove(
            name: "Parallaxe",
            start: RigPose(pan: -0.5, tilt: 0, zoom: 1.2),
            end: RigPose(pan: 0.5, tilt: 0, zoom: 1.2),
            frameCount: 48,
            easing: .linear,
            settleSeconds: 0.35
        )
    }
}
