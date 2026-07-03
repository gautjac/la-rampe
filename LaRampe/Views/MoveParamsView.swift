import SwiftUI

/// The keyframe + parameters panel: capture A / capture B, frame count, easing, settle time, and
/// desk transforms (reverse / mirror). Assembling a move here is the whole setup ritual.
struct MoveParamsView: View {
    @Environment(MotionEngine.self) private var engine
    var onSave: () -> Void

    private let frameOptions = [12, 24, 36, 48, 72, 96]

    var body: some View {
        @Bindable var engine = engine
        VStack(spacing: 14) {
            // Keyframe capture
            HStack(spacing: 10) {
                keyframeButton(
                    title: "Poser A (départ)",
                    detail: poseDetail(engine.start),
                    tint: Theme.accent,
                    captured: engine.startCaptured
                ) { engine.captureStart() }

                keyframeButton(
                    title: "Poser B (fin)",
                    detail: poseDetail(engine.end),
                    tint: Theme.reticle,
                    captured: engine.endCaptured
                ) { engine.captureEnd() }
            }

            Divider().overlay(Theme.hairline)

            // Frames
            VStack(alignment: .leading, spacing: 8) {
                labelRow("IMAGES", value: "\(engine.frameCount)")
                HStack(spacing: 8) {
                    ForEach(frameOptions, id: \.self) { n in
                        Button {
                            engine.frameCount = n
                            engine.resetRun()
                        } label: {
                            Text("\(n)")
                                .font(Theme.mono(14, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .foregroundStyle(engine.frameCount == n ? Theme.panel : Theme.textSecondary)
                                .background(
                                    RoundedRectangle(cornerRadius: 9)
                                        .fill(engine.frameCount == n ? Theme.accent : Theme.panelInset)
                                )
                                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.hairline))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Easing
            VStack(alignment: .leading, spacing: 8) {
                labelRow("COURBE", value: engine.easing.titleFR)
                Picker("Courbe", selection: $engine.easing) {
                    ForEach(Easing.allCases) { e in
                        Text(e.titleFR).tag(e)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: engine.easing) { _, _ in engine.resetRun() }
            }

            // Settle
            VStack(alignment: .leading, spacing: 6) {
                labelRow("STABILISATION", value: String(format: "%.1f s", engine.settleSeconds))
                Slider(value: $engine.settleSeconds, in: 0...2, step: 0.1)
                    .tint(Theme.accent)
            }

            Divider().overlay(Theme.hairline)

            // Transforms + save
            HStack(spacing: 10) {
                transformButton("Inverser", system: "arrow.left.arrow.right") { engine.reverseOnDesk() }
                transformButton("Miroir", system: "arrow.left.and.right.righttriangle.left.righttriangle.right") { engine.mirrorOnDesk() }
                Button(action: onSave) {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.down.fill").font(.system(size: 12, weight: .semibold))
                        Text("Enregistrer").font(.system(size: 12, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .foregroundStyle(Theme.panel)
                    .background(RoundedRectangle(cornerRadius: 11).fill(Theme.ready))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Bits

    private func poseDetail(_ p: RigPose) -> String {
        String(format: "%+.0f° %+.0f° ×%.1f", p.panDegrees, p.tiltDegrees, p.zoom)
    }

    private func labelRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label).font(.system(size: 10, weight: .semibold)).tracking(1.2)
                .foregroundStyle(Theme.textFaint)
            Spacer()
            Text(value).font(Theme.mono(13)).foregroundStyle(Theme.textSecondary)
        }
    }

    private func keyframeButton(title: String, detail: String, tint: Color, captured: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Circle().fill(tint).frame(width: 8, height: 8)
                    Text(title).font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    if captured {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(tint)
                    }
                }
                Text(detail).font(Theme.mono(12)).foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.panelInset))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(tint.opacity(0.4), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func transformButton(_ title: String, system: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: system).font(.system(size: 12, weight: .semibold))
                Text(title).font(.system(size: 12, weight: .semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 40)
            .foregroundStyle(Theme.textSecondary)
            .background(RoundedRectangle(cornerRadius: 11).fill(Theme.panelInset))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.hairline))
        }
        .buttonStyle(.plain)
    }
}
