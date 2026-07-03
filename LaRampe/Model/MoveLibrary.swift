import Foundation
import Observation

/// Persists the user's saved camera moves as Codable JSON in Application Support. Pure model
/// layer — no UI, no hardware. The store is deterministic and unit-testable via `makeInMemory`
/// (which skips disk) and via the pure `encode`/`decode` round-trip.
@MainActor
@Observable
final class MoveLibrary {
    private(set) var moves: [CameraMove] = []

    /// When nil, the store is in-memory only (tests / previews) and never touches disk.
    private let fileURL: URL?

    // MARK: - Init

    /// The on-disk store used by the running app.
    static func shared() -> MoveLibrary {
        let dir = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first!
            .appendingPathComponent("LaRampe", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("moves.json")
        let lib = MoveLibrary(fileURL: url)
        lib.load()
        if lib.moves.isEmpty {
            lib.moves = [.sampleReveal(), .sampleParallax()]
            lib.save()
        }
        return lib
    }

    /// An in-memory store for previews and tests.
    static func makeInMemory(seed: [CameraMove] = []) -> MoveLibrary {
        let lib = MoveLibrary(fileURL: nil)
        lib.moves = seed
        return lib
    }

    private init(fileURL: URL?) {
        self.fileURL = fileURL
    }

    // MARK: - Mutations

    func add(_ move: CameraMove) {
        moves.insert(move, at: 0)
        save()
    }

    /// Insert or replace by id.
    func upsert(_ move: CameraMove) {
        if let idx = moves.firstIndex(where: { $0.id == move.id }) {
            moves[idx] = move
        } else {
            moves.insert(move, at: 0)
        }
        save()
    }

    func delete(_ move: CameraMove) {
        moves.removeAll { $0.id == move.id }
        save()
    }

    func delete(at offsets: IndexSet) {
        moves.remove(atOffsets: offsets)
        save()
    }

    func rename(_ move: CameraMove, to name: String) {
        guard let idx = moves.firstIndex(where: { $0.id == move.id }) else { return }
        moves[idx].name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        save()
    }

    // MARK: - Persistence (pure Codable round-trip is directly testable)

    func load() {
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else { return }
        if let decoded = try? Self.decoder.decode([CameraMove].self, from: data) {
            moves = decoded
        }
    }

    func save() {
        guard let fileURL else { return }
        guard let data = try? Self.encoder.encode(moves) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    nonisolated static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    nonisolated static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
