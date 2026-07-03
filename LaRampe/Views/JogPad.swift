import SwiftUI

/// A 2-axis jog pad: drag anywhere on the plate to set the live pan/tilt directly (the whole
/// plate maps to the head's travel), or use the fine/coarse nudge buttons around it for precise
/// single-step moves. Feeds `MotionEngine.setLivePose` / `.jog`.
struct JogPad: View {
    @Environment(MotionEngine.self) private var engine

    /// Fine and coarse step sizes in radians (≈0.6° and ≈3.4°).
    private let fine = 0.010
    private let coarse = 0.060

    @State private var dragging = false

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Label("MANETTE", systemImage: "dpad")
                    .font(.system(size: 10, weight: .semibold)).tracking(1.2)
                    .foregroundStyle(Theme.textFaint)
                Spacer()
                Toggle("Fin", isOn: .constant(true)).labelsHidden().hidden() // spacing anchor
            }

            GeometryReader { geo in
                let plate = geo.frame(in: .local)
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.panelInset)
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Theme.hairline, lineWidth: 1)
                    // cross-hair
                    Path { p in
                        p.move(to: CGPoint(x: plate.midX, y: plate.minY + 8)); p.addLine(to: CGPoint(x: plate.midX, y: plate.maxY - 8))
                        p.move(to: CGPoint(x: plate.minX + 8, y: plate.midY)); p.addLine(to: CGPoint(x: plate.maxX - 8, y: plate.midY))
                    }.stroke(Theme.hairline, lineWidth: 1)

                    // live knob
                    let knob = knobPoint(in: plate)
                    Circle()
                        .fill(dragging ? Theme.accent : Theme.reticle)
                        .frame(width: 26, height: 26)
                        .position(knob)
                        .shadow(color: (dragging ? Theme.accent : Theme.reticle).opacity(0.6), radius: 8)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            dragging = true
                            let nx = (g.location.x - plate.minX) / max(1, plate.width)   // 0…1
                            let ny = (g.location.y - plate.minY) / max(1, plate.height)  // 0…1
                            let pan = (Double(nx) * 2 - 1) * RigPose.panLimit
                            let tilt = -(Double(ny) * 2 - 1) * RigPose.tiltLimit
                            var pose = engine.livePose
                            pose.pan = pan
                            pose.tilt = tilt
                            engine.setLivePose(pose)
                        }
                        .onEnded { _ in dragging = false }
                )
            }
            .frame(height: 150)

            // Nudge cluster
            HStack(spacing: 20) {
                nudgeStepper
                Spacer()
                dPad
            }
        }
    }

    private func knobPoint(in plate: CGRect) -> CGPoint {
        let pose = engine.livePose
        let nx = (pose.pan / RigPose.panLimit + 1) / 2
        let ny = (pose.tilt / RigPose.tiltLimit + 1) / 2
        return CGPoint(
            x: plate.minX + CGFloat(nx) * plate.width,
            y: plate.maxY - CGFloat(ny) * plate.height
        )
    }

    // MARK: - Nudge controls

    @State private var useCoarse = false
    private var step: Double { useCoarse ? coarse : fine }

    private var nudgeStepper: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Pas", selection: $useCoarse) {
                Text("Fin").tag(false)
                Text("Grossier").tag(true)
            }
            .pickerStyle(.segmented)
            .frame(width: 150)

            HStack(spacing: 10) {
                zoomButton(system: "minus.magnifyingglass") { engine.jog(zoomDelta: -0.15) }
                Text(String(format: "×%.2f", engine.livePose.zoom))
                    .font(Theme.mono(14)).foregroundStyle(Theme.textSecondary).frame(width: 52)
                zoomButton(system: "plus.magnifyingglass") { engine.jog(zoomDelta: 0.15) }
            }
        }
    }

    private func zoomButton(system: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: system).font(.system(size: 16, weight: .semibold))
                .frame(width: 40, height: 34)
                .background(RoundedRectangle(cornerRadius: 9).fill(Theme.panelInset))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.hairline))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.textPrimary)
    }

    private var dPad: some View {
        VStack(spacing: 6) {
            arrow("chevron.up") { engine.jog(tiltDelta: step) }
            HStack(spacing: 6) {
                arrow("chevron.left") { engine.jog(panDelta: -step) }
                Circle().fill(Theme.panelInset).frame(width: 40, height: 40)
                    .overlay(Circle().strokeBorder(Theme.hairline))
                    .overlay(Image(systemName: "scope").font(.system(size: 14)).foregroundStyle(Theme.textFaint))
                arrow("chevron.right") { engine.jog(panDelta: step) }
            }
            arrow("chevron.down") { engine.jog(tiltDelta: -step) }
        }
    }

    private func arrow(_ system: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: system).font(.system(size: 16, weight: .bold))
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.panelInset))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.hairline))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.accent)
    }
}
