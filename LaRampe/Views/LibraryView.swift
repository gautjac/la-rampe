import SwiftUI

/// The saved-moves library: name, summary, and quick actions (load onto desk, reverse, mirror,
/// delete). Reverse/mirror here operate on the stored move via `CameraMove`'s pure transforms.
struct LibraryView: View {
    @Environment(MoveLibrary.self) private var library
    @Environment(MotionEngine.self) private var engine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.panel.ignoresSafeArea()
                if library.moves.isEmpty {
                    ContentUnavailableView(
                        "Aucun mouvement",
                        systemImage: "film.stack",
                        description: Text("Compose un mouvement sur le banc, puis enregistre-le.")
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(library.moves) { move in
                                row(move)
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .navigationTitle("Bibliothèque")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func row(_ move: CameraMove) -> some View {
        PanelCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(move.name).font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.textPrimary)
                        Text(move.summaryFR).font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    // mini scope thumbnail
                    PoseScope(start: move.start, end: move.end, live: move.start,
                              easing: move.easing, frameCount: move.frameCount)
                        .frame(width: 78, height: 60)
                }

                HStack(spacing: 8) {
                    action("Charger", system: "arrow.down.to.line", tint: Theme.accent) {
                        engine.load(move)
                        dismiss()
                    }
                    action("Inverser", system: "arrow.left.arrow.right") {
                        library.upsert(move.reversed())
                    }
                    action("Miroir", system: "arrow.left.and.right") {
                        library.upsert(move.mirrored())
                    }
                    action("", system: "trash", tint: Theme.danger) {
                        library.delete(move)
                    }
                }
            }
        }
    }

    private func action(_ title: String, system: String, tint: Color = Theme.textSecondary, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 5) {
                Image(systemName: system).font(.system(size: 12, weight: .semibold))
                if !title.isEmpty { Text(title).font(.system(size: 12, weight: .semibold)) }
            }
            .frame(maxWidth: title.isEmpty ? 44 : .infinity, minHeight: 36)
            .foregroundStyle(tint)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.panelInset))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.hairline))
        }
        .buttonStyle(.plain)
    }
}
