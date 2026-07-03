import Foundation

/// Whether a DockKit accessory is present and what it's doing — drives the whole UI's mode.
/// When there's no live stand (Simulator, no hardware, or OS gap) the app runs the
/// **simulated-rig** path so it's fully usable and demoable.
enum RigConnection: Equatable, Sendable {
    case searching                  // looking for an accessory
    case connected(name: String)    // a real DockKit stand is docked
    case unsupported                // DockKit unavailable on this OS/build
    case noStand                    // supported but nothing docked (Simulator / common case)

    var isLive: Bool {
        if case .connected = self { return true }
        return false
    }

    /// True whenever we're driving the on-screen simulated rig rather than real hardware.
    var isSimulated: Bool { !isLive }

    var labelFR: String {
        switch self {
        case .searching: return "Recherche d'un support…"
        case .connected(let name): return name
        case .unsupported: return "Support motorisé requis"
        case .noStand: return "Rampe simulée"
        }
    }

    var labelEN: String {
        switch self {
        case .searching: return "Searching for a stand…"
        case .connected(let name): return name
        case .unsupported: return "Motorized stand required"
        case .noStand: return "Simulated rig"
        }
    }

    var symbol: String {
        switch self {
        case .searching: return "dot.radiowaves.left.and.right"
        case .connected: return "dock.rectangle"
        case .unsupported: return "exclamationmark.triangle"
        case .noStand: return "cube.transparent"
        }
    }
}
