import Foundation

/// The interpolation curve applied across a move's frames. The executor asks the curve to
/// map a linear progress `p` ∈ [0,1] (frame i of N) to an eased progress, so a dolly can
/// glide in and settle out rather than lurching at constant speed.
enum Easing: String, CaseIterable, Codable, Identifiable, Sendable {
    case linear
    case easeIn
    case easeOut
    case easeInOut

    var id: String { rawValue }

    /// Map linear progress `p` ∈ [0,1] to eased progress ∈ [0,1].
    /// All curves are anchored: `apply(0) == 0` and `apply(1) == 1`.
    func apply(_ p: Double) -> Double {
        let x = min(max(p, 0), 1)
        switch self {
        case .linear:
            return x
        case .easeIn:
            // Quadratic ease-in: accelerates from rest.
            return x * x
        case .easeOut:
            // Quadratic ease-out: decelerates to rest.
            return x * (2 - x)
        case .easeInOut:
            // Smooth cubic S-curve (smoothstep): rest at both ends.
            return x * x * (3 - 2 * x)
        }
    }

    var titleFR: String {
        switch self {
        case .linear: return "Linéaire"
        case .easeIn: return "Départ doux"
        case .easeOut: return "Arrivée douce"
        case .easeInOut: return "Doux aux deux bouts"
        }
    }

    var titleEN: String {
        switch self {
        case .linear: return "Linear"
        case .easeIn: return "Ease in"
        case .easeOut: return "Ease out"
        case .easeInOut: return "Ease in-out"
        }
    }

    var symbol: String {
        switch self {
        case .linear: return "line.diagonal"
        case .easeIn: return "arrow.up.right"
        case .easeOut: return "arrow.up.right.circle"
        case .easeInOut: return "point.topleft.down.to.point.bottomright.curvepath"
        }
    }
}
