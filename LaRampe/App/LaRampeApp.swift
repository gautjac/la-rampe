import SwiftUI

@main
struct LaRampeApp: App {
    @State private var dock = DockController()
    @State private var engine: MotionEngine
    @State private var camera = CameraService()
    @State private var library = MoveLibrary.shared()

    init() {
        let d = DockController()
        _dock = State(initialValue: d)
        _engine = State(initialValue: MotionEngine(dock: d))
    }

    var body: some Scene {
        WindowGroup {
            DeskView()
                .environment(dock)
                .environment(engine)
                .environment(camera)
                .environment(library)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .task {
                    dock.begin()
                }
        }
    }
}
