import CoreGraphics
import Foundation

/// A single physical pose of the rig: where the head points and how tight the frame is.
/// Shared by the real-stand path (mirrors DockKit orientation) and the simulated path
/// (the on-screen jog pad + preview). All angles are in **radians**.
///
/// This is the atom of a motion-control move: a START pose and an END pose, with the
/// executor stepping through the interpolated poses one micro-step per captured frame.
struct RigPose: Equatable, Hashable, Codable, Sendable {
    /// Camera yaw, + = pans right, in radians.
    var pan: Double = 0
    /// Camera pitch, + = tilts up, in radians.
    var tilt: Double = 0
    /// Zoom factor: 1.0 = widest … higher = tighter.
    var zoom: Double = 1.0

    init(pan: Double = 0, tilt: Double = 0, zoom: Double = 1.0) {
        self.pan = pan
        self.tilt = tilt
        self.zoom = zoom
    }

    static let neutral = RigPose(pan: 0, tilt: 0, zoom: 1.0)

    // MARK: - Soft mechanical limits

    /// Soft limits mirror a real DockKit gimbal's travel so the jog pad and computed moves
    /// never command an angle the head can't reach. Clamped everywhere a pose is set.
    static let panLimit = 0.95      // ≈ ±54°
    static let tiltLimit = 0.55     // ≈ ±31°
    static let zoomRange: ClosedRange<Double> = 1.0...6.0

    var isWithinLimits: Bool {
        abs(pan) <= Self.panLimit + 1e-9 &&
        abs(tilt) <= Self.tiltLimit + 1e-9 &&
        Self.zoomRange.contains(clampedZoom)
    }

    private var clampedZoom: Double {
        min(max(zoom, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
    }

    /// Clamp this pose into the soft limits, in place.
    mutating func clamp() {
        pan = min(max(pan, -Self.panLimit), Self.panLimit)
        tilt = min(max(tilt, -Self.tiltLimit), Self.tiltLimit)
        zoom = clampedZoom
    }

    /// A clamped copy of this pose.
    func clamped() -> RigPose {
        var p = self
        p.clamp()
        return p
    }

    /// Component-wise linear interpolation toward another pose by `t` ∈ [0,1].
    /// `t` is expected to already carry any easing (see `Easing`).
    func lerp(to other: RigPose, t: Double) -> RigPose {
        let k = min(max(t, 0), 1)
        // Return endpoints exactly so a keyframed A→B move lands precisely on its poses,
        // free of floating-point drift (e.g. -0.4 + 0.8 ≠ 0.4 in binary).
        if k == 0 { return self }
        if k == 1 { return other }
        return RigPose(
            pan: pan + (other.pan - pan) * k,
            tilt: tilt + (other.tilt - tilt) * k,
            zoom: zoom + (other.zoom - zoom) * k
        )
    }

    // MARK: - Display helpers

    /// Pan in degrees, for the desk readout.
    var panDegrees: Double { pan * 180 / .pi }
    /// Tilt in degrees, for the desk readout.
    var tiltDegrees: Double { tilt * 180 / .pi }
}
