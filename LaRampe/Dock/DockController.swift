import CoreGraphics
import Foundation
import Observation
#if canImport(DockKit)
import DockKit
#endif
#if canImport(Spatial)
import Spatial
#endif

/// Thin, defensive bridge to a motorized DockKit stand. Everything here is guarded by both
/// `@available(iOS 17, *)` and a runtime connection check, so the app stays fully functional
/// via the **simulated-rig** path when no stand, no DockKit, or the Simulator is in play. It
/// never crashes; it degrades to `.noStand`.
///
/// La Rampe's needs are narrower than a follow-focus app: it commands the head to a specific
/// **absolute** pan/tilt (one interpolated pose per captured frame) and waits for it to settle.
/// It maps onto DockKit as:
///  - observe `DockAccessoryManager.shared.accessoryStateChanges` → connection state
///  - command an absolute orientation with `DockAccessory.setOrientation(_:duration:relative:)`
///    passing a `Spatial.Vector3D` of (pitch=tilt, yaw=pan, roll=0) in radians
///  - small relative nudges for the manual jog pad via the same call with `relative: true`
///  - read live orientation from the accessory's `trackingStates` when available
///
/// DockKit's async `setOrientation` is iOS 18+. The throwing **synchronous** overload that
/// returns a `Progress` is available on iOS 17, so on 17 we use that and await settling with a
/// timed sleep; on 18+ we prefer the async overload and await it directly.
@MainActor
@Observable
final class DockController {

    private(set) var connection: RigConnection = .searching
    /// The rig's live orientation as last reported by the accessory (radians), when available.
    private(set) var reportedPose: RigPose? = nil
    private(set) var lastError: String? = nil

    /// DockKit is available from iOS 17.
    var isSupported: Bool {
        if #available(iOS 17, *) { return true }
        return false
    }

    #if canImport(DockKit)
    private var accessory: AnyObject?
    private var observeTask: Task<Void, Never>?
    #endif

    // MARK: - Lifecycle

    func begin() {
        guard isSupported else { connection = .unsupported; return }
        #if canImport(DockKit)
        if #available(iOS 17, *) {
            observeAccessories()
        } else {
            connection = .noStand
        }
        #else
        connection = .noStand
        #endif
    }

    func end() {
        #if canImport(DockKit)
        observeTask?.cancel(); observeTask = nil
        #endif
    }

    // MARK: - Accessory observation

    #if canImport(DockKit)
    @available(iOS 17, *)
    private func observeAccessories() {
        observeTask?.cancel()
        connection = .searching
        // If nothing connects shortly, land on `.noStand` rather than spinning forever, so the
        // simulated-rig UI takes over quickly on the Simulator and on phones with no stand.
        let grace = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if case .searching = connection { connection = .noStand }
        }
        observeTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let changes = try DockAccessoryManager.shared.accessoryStateChanges
                for await change in changes {
                    grace.cancel()
                    self.handle(change)
                }
            } catch {
                grace.cancel()
                if case .searching = self.connection { self.connection = .noStand }
            }
        }
    }

    @available(iOS 17, *)
    private func handle(_ change: DockAccessory.StateChange) {
        switch change.state {
        case .docked:
            self.accessory = change.accessory
            let name = change.accessory?.identifier.name ?? "Support DockKit"
            self.connection = .connected(name: name.isEmpty ? "Support DockKit" : name)
        case .undocked:
            self.accessory = nil
            self.reportedPose = nil
            self.connection = .noStand
        @unknown default:
            break
        }
    }

    @available(iOS 17, *)
    private var dock: DockAccessory? { accessory as? DockAccessory }
    #endif

    // MARK: - Absolute orientation (one pose per frame — the core of motion control)

    /// Command the head to an **absolute** pose over `duration` seconds, then return once the
    /// move has been dispatched. On a live stand this drives the motors; on the simulated path
    /// it's a no-op (the `MotionEngine` animates the on-screen rig instead).
    ///
    /// Uses the async `setOrientation` on iOS 18+, and the iOS-17 throwing synchronous overload
    /// (returns a `Progress`) as a fallback. Both are guarded so a build for `generic/platform=iOS`
    /// compiles cleanly.
    func command(pose: RigPose, duration: Double) async {
        guard connection.isLive else { return }
        #if canImport(DockKit) && canImport(Spatial)
        if #available(iOS 17, *), let dock {
            // Spatial.Vector3D maps to (pitch=x=tilt, yaw=y=pan, roll=z=0) in radians.
            let v = Vector3D(x: pose.tilt, y: pose.pan, z: 0)
            if #available(iOS 18, *) {
                do {
                    _ = try await dock.setOrientation(v, duration: .seconds(duration), relative: false)
                } catch {
                    self.lastError = error.localizedDescription
                }
            } else {
                // iOS 17: throwing synchronous overload returns a Progress; kick it off, then
                // give the motors the same wall-clock time to travel before we let the caller
                // proceed to settle + capture.
                do {
                    _ = try dock.setOrientation(v, duration: .seconds(duration), relative: false)
                    try? await Task.sleep(nanoseconds: UInt64(max(0, duration) * 1_000_000_000))
                } catch {
                    self.lastError = error.localizedDescription
                }
            }
        }
        #endif
    }

    /// A relative nudge for the manual jog pad when a real stand is attached (small step).
    func nudge(panDelta: Double, tiltDelta: Double) {
        guard connection.isLive else { return }
        #if canImport(DockKit) && canImport(Spatial)
        if #available(iOS 17, *), let dock {
            let v = Vector3D(x: tiltDelta, y: panDelta, z: 0)
            Task { @MainActor in
                if #available(iOS 18, *) {
                    _ = try? await dock.setOrientation(v, duration: .seconds(0.15), relative: true)
                } else {
                    _ = try? dock.setOrientation(v, duration: .seconds(0.15), relative: true)
                }
            }
        }
        #endif
    }

    /// Friendly canned animation the stand can perform (e.g. a nod when a sequence wraps).
    func celebrate() {
        guard connection.isLive else { return }
        #if canImport(DockKit)
        if #available(iOS 17, *), let dock {
            Task { _ = try? await dock.animate(motion: .yes) }
        }
        #endif
    }
}
