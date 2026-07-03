import SwiftUI

/// The step-per-frame transport: the frame counter, the big "advance one frame" action, the
/// dry-run, home, and optional per-step shutter. This is where a stop-motion shooter lives —
/// advance, capture, advance, capture.
struct TransportView: View {
    @Environment(MotionEngine.self) private var engine
    @Environment(CameraService.self) private var camera
    var captureEnabled: Bool

    var body: some View {
        VStack(spacing: 14) {
            counter

            // Progress rail across the frames
            frameRail

            // Primary transport row
            HStack(spacing: 12) {
                transportButton(system: "backward.frame.fill", tint: Theme.textSecondary,
                                disabled: engine.isBusy || engine.currentFrame <= 0) {
                    Task { await engine.retreatFrame() }
                }

                // The star: advance one frame + (optionally) capture
                Button {
                    Task {
                        await engine.advanceFrame()
                        if captureEnabled { camera.captureFrame() }
                    }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: engine.isSettling ? "hourglass" : "forward.frame.fill")
                            .font(.system(size: 22, weight: .bold))
                        Text(captureEnabled ? "Avancer + capturer" : "Avancer d'une image")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 62)
                    .foregroundStyle(Theme.panel)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(engine.isAtEnd ? Theme.ready : Theme.accent)
                    )
                }
                .buttonStyle(.plain)
                .disabled(engine.isBusy || engine.isAtEnd)
                .opacity((engine.isBusy || engine.isAtEnd) ? 0.5 : 1)

                transportButton(system: "forward.frame", tint: Theme.textSecondary,
                                disabled: engine.isBusy || engine.isAtEnd) {
                    Task { await engine.advanceFrame() }
                }
            }

            // Secondary row: go to start, dry-run, home
            HStack(spacing: 10) {
                secondaryButton("Aller à A", system: "backward.end.fill") {
                    Task { await engine.goToStart() }
                }
                secondaryButton(engine.isBusy && engine.dryRunProgress > 0 && engine.dryRunProgress < 1 ? "Arrêter" : "Aperçu",
                                system: "play.fill",
                                tint: Theme.reticle) {
                    if engine.dryRunProgress > 0 && engine.dryRunProgress < 1 {
                        engine.cancelDryRun()
                    } else {
                        engine.startDryRun()
                    }
                }
                secondaryButton("Origine", system: "house.fill", tint: Theme.accent) {
                    Task { await engine.home() }
                }
            }
        }
    }

    // MARK: - Counter

    private var counter: some View {
        HStack(alignment: .lastTextBaseline, spacing: 6) {
            Text(String(format: "%02d", max(0, engine.currentFrame) + (engine.currentFrame >= 0 ? 1 : 0)))
                .font(Theme.mono(40, weight: .bold))
                .foregroundStyle(engine.isAtEnd ? Theme.ready : Theme.reticle)
                .contentTransition(.numericText())
            Text("/ \(engine.frameCount)")
                .font(Theme.mono(20)).foregroundStyle(Theme.textFaint)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                let step = engine.currentStepDegrees
                Text(String(format: "pas %+.2f° / %+.2f°", step.pan, step.tilt))
                    .font(Theme.mono(12)).foregroundStyle(Theme.textSecondary)
                if captureEnabled {
                    Text("\(camera.capturedCount) capt.")
                        .font(Theme.mono(12)).foregroundStyle(Theme.ready)
                } else {
                    Text("\(engine.framesRemaining) restantes")
                        .font(Theme.mono(12)).foregroundStyle(Theme.textFaint)
                }
            }
        }
    }

    private var frameRail: some View {
        GeometryReader { geo in
            let n = max(2, engine.frameCount)
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.panelInset).frame(height: 6)
                let prog = engine.currentFrame < 0 ? 0 : Double(engine.currentFrame) / Double(n - 1)
                Capsule()
                    .fill(LinearGradient(colors: [Theme.accent, Theme.reticle], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(6, w * prog), height: 6)
                // frame ticks
                ForEach(0..<n, id: \.self) { i in
                    let x = w * Double(i) / Double(n - 1)
                    Circle()
                        .fill(i <= engine.currentFrame ? Theme.reticle : Theme.hairline)
                        .frame(width: 4, height: 4)
                        .position(x: min(max(2, x), w - 2), y: 3)
                }
            }
        }
        .frame(height: 8)
    }

    // MARK: - Buttons

    private func transportButton(system: String, tint: Color, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: system).font(.system(size: 18, weight: .semibold))
                .frame(width: 52, height: 62)
                .foregroundStyle(tint)
                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.panelInset))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.hairline))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
    }

    private func secondaryButton(_ title: String, system: String, tint: Color = Theme.textSecondary, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: system).font(.system(size: 12, weight: .semibold))
                Text(title).font(.system(size: 12, weight: .semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 40)
            .foregroundStyle(tint)
            .background(RoundedRectangle(cornerRadius: 11).fill(Theme.panelInset))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.hairline))
        }
        .buttonStyle(.plain)
        .disabled(engine.isBusy && !(engine.dryRunProgress > 0 && engine.dryRunProgress < 1))
    }
}
