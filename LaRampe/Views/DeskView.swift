import SwiftUI

/// The motion-control desk — the whole app on one scroll. Top to bottom: status, the viewport
/// (pose scope, or live camera when integrated capture is on), the jog pad, keyframe/params, and
/// the step-per-frame transport. Designed to be worked one-handed beside a stop-motion set.
struct DeskView: View {
    @Environment(DockController.self) private var dock
    @Environment(MotionEngine.self) private var engine
    @Environment(CameraService.self) private var camera
    @Environment(MoveLibrary.self) private var library

    @State private var showLibrary = false
    @State private var showSaveSheet = false
    @State private var captureMode = false
    @State private var draftName = ""

    var body: some View {
        ZStack {
            Theme.panel.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    StatusBarView()

                    viewport

                    // Live pose readouts
                    PanelCard(padding: 14) {
                        HStack {
                            Readout(label: "PANO", value: String(format: "%+.1f°", engine.livePose.panDegrees), tint: Theme.reticle)
                            Spacer()
                            Readout(label: "TILT", value: String(format: "%+.1f°", engine.livePose.tiltDegrees), tint: Theme.reticle)
                            Spacer()
                            Readout(label: "ZOOM", value: String(format: "×%.2f", engine.livePose.zoom), tint: Theme.reticle)
                            Spacer()
                            Readout(label: "COURSE", value: String(format: "%.0f°", engine.move.travelMagnitude * 180 / .pi), tint: Theme.accent)
                        }
                    }

                    PanelCard { JogPad() }

                    PanelCard {
                        MoveParamsView {
                            draftName = engine.moveName
                            showSaveSheet = true
                        }
                    }

                    PanelCard { TransportView(captureEnabled: captureMode) }

                    footerButtons
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
        }
        .sheet(isPresented: $showLibrary) { LibraryView() }
        .alert("Enregistrer le mouvement", isPresented: $showSaveSheet) {
            TextField("Nom", text: $draftName)
            Button("Enregistrer") {
                var m = engine.move
                m.name = draftName.trimmingCharacters(in: .whitespaces).isEmpty ? "Mouvement" : draftName
                library.add(m)
                engine.moveName = m.name
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text(engine.move.summaryFR)
        }
        .onChange(of: captureMode) { _, on in
            Task {
                if on {
                    await camera.prepare()
                    camera.start()
                    camera.resetCount()
                } else {
                    camera.stop()
                }
            }
        }
    }

    // MARK: - Viewport

    @ViewBuilder
    private var viewport: some View {
        ZStack {
            if captureMode && camera.state == .ready {
                CameraPreview(session: camera.session)
                    .aspectRatio(3.0/4.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(alignment: .topLeading) {
                        // Overlay the pose scope small in the corner while filming.
                        PoseScope(start: engine.start, end: engine.end, live: engine.livePose,
                                  easing: engine.easing, frameCount: engine.frameCount,
                                  currentFrame: engine.currentFrame)
                            .frame(width: 110, height: 86)
                            .padding(10)
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.hairline)
                    )
            } else {
                PoseScope(start: engine.start, end: engine.end, live: engine.livePose,
                          easing: engine.easing, frameCount: engine.frameCount,
                          currentFrame: engine.currentFrame)
                    .frame(height: 240)
                if captureMode && camera.state == .unavailable {
                    Text("Caméra indisponible (Simulateur) — le banc reste pilotable")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.textFaint)
                        .padding(8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 8)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
        }
    }

    // MARK: - Footer

    private var footerButtons: some View {
        HStack(spacing: 10) {
            Button {
                captureMode.toggle()
            } label: {
                footerLabel(captureMode ? "Capture ON" : "Capture intégrée",
                            system: captureMode ? "camera.fill" : "camera",
                            tint: captureMode ? Theme.ready : Theme.textSecondary)
            }
            .buttonStyle(.plain)

            Button { showLibrary = true } label: {
                footerLabel("Bibliothèque (\(library.moves.count))", system: "film.stack", tint: Theme.textSecondary)
            }
            .buttonStyle(.plain)
        }
    }

    private func footerLabel(_ title: String, system: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: system).font(.system(size: 13, weight: .semibold))
            Text(title).font(.system(size: 13, weight: .semibold))
        }
        .frame(maxWidth: .infinity, minHeight: 46)
        .foregroundStyle(tint)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.panelRaised))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.hairline))
    }
}
