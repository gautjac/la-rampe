import SwiftUI

/// A schematic "scope" that plots the pan/tilt plane: START (amber ring), END (cyan ring), the
/// interpolated path between them, and the LIVE pose (filled reticle). Reads like a motion-control
/// head's travel diagram. Pure visualization of the current desk state.
struct PoseScope: View {
    let start: RigPose
    let end: RigPose
    let live: RigPose
    let easing: Easing
    let frameCount: Int
    /// Optional current frame to highlight along the path.
    var currentFrame: Int? = nil

    var body: some View {
        GeometryReader { geo in
            let rect = geo.frame(in: .local)
            let inset: CGFloat = 22
            let plot = rect.insetBy(dx: inset, dy: inset)

            ZStack {
                grid(in: plot)
                path(in: plot)
                // START & END markers
                marker(pose: start, in: plot, color: Theme.accent, filled: false, label: "A")
                marker(pose: end, in: plot, color: Theme.reticle, filled: false, label: "B")
                // Current-frame dot along the path
                if let f = currentFrame, f >= 0 {
                    let p = poseForFrame(f)
                    Circle()
                        .fill(Theme.ready)
                        .frame(width: 10, height: 10)
                        .position(point(for: p, in: plot))
                        .shadow(color: Theme.ready.opacity(0.7), radius: 6)
                }
                // LIVE reticle
                liveReticle(in: plot)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.panelInset)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1)
        )
    }

    // MARK: - Geometry

    private func point(for pose: RigPose, in plot: CGRect) -> CGPoint {
        // pan ∈ [-panLimit, panLimit] → x ; tilt ∈ [-tiltLimit, tiltLimit] → y (inverted)
        let nx = (pose.pan / RigPose.panLimit + 1) / 2
        let ny = (pose.tilt / RigPose.tiltLimit + 1) / 2
        return CGPoint(
            x: plot.minX + CGFloat(nx) * plot.width,
            y: plot.maxY - CGFloat(ny) * plot.height
        )
    }

    private func poseForFrame(_ f: Int) -> RigPose {
        let n = max(2, frameCount)
        let t = easing.apply(Double(min(max(f, 0), n - 1)) / Double(n - 1))
        return start.lerp(to: end, t: t)
    }

    // MARK: - Layers

    private func grid(in plot: CGRect) -> some View {
        Path { p in
            // Cross-hairs at center (neutral pose).
            let c = point(for: .neutral, in: plot)
            p.move(to: CGPoint(x: plot.minX, y: c.y)); p.addLine(to: CGPoint(x: plot.maxX, y: c.y))
            p.move(to: CGPoint(x: c.x, y: plot.minY)); p.addLine(to: CGPoint(x: c.x, y: plot.maxY))
            // Border
            p.addRect(plot)
        }
        .stroke(Theme.hairline, lineWidth: 1)
    }

    private func path(in plot: CGRect) -> some View {
        Path { p in
            let n = max(2, frameCount)
            for i in 0..<n {
                let pt = point(for: poseForFrame(i), in: plot)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
        }
        .stroke(
            LinearGradient(colors: [Theme.accent, Theme.reticle],
                           startPoint: .leading, endPoint: .trailing),
            style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 5])
        )
    }

    private func marker(pose: RigPose, in plot: CGRect, color: Color, filled: Bool, label: String) -> some View {
        let pt = point(for: pose, in: plot)
        return ZStack {
            Circle().strokeBorder(color, lineWidth: 2).frame(width: 18, height: 18)
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
                .offset(y: -16)
        }
        .position(pt)
    }

    private func liveReticle(in plot: CGRect) -> some View {
        let pt = point(for: live, in: plot)
        return ZStack {
            Circle().fill(Theme.reticle.opacity(0.18)).frame(width: 26, height: 26)
            Circle().fill(Theme.reticle).frame(width: 8, height: 8)
            Path { p in
                p.move(to: CGPoint(x: -13, y: 0)); p.addLine(to: CGPoint(x: -4, y: 0))
                p.move(to: CGPoint(x: 4, y: 0)); p.addLine(to: CGPoint(x: 13, y: 0))
                p.move(to: CGPoint(x: 0, y: -13)); p.addLine(to: CGPoint(x: 0, y: -4))
                p.move(to: CGPoint(x: 0, y: 4)); p.addLine(to: CGPoint(x: 0, y: 13))
            }
            .stroke(Theme.reticle, lineWidth: 1.5)
            .frame(width: 26, height: 26)
        }
        .position(pt)
        .shadow(color: Theme.reticle.opacity(0.6), radius: 8)
    }
}
