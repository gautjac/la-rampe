import Testing
import Foundation
@testable import LaRampe

/// Pure-logic unit tests. None of these touch DockKit, the camera, or the disk — they exercise
/// exactly the motion-control math that must be correct before a single frame is shot:
/// pose interpolation across N frames, easing curves, reverse/mirror, soft-limit clamping, and
/// the Codable round-trip. They run on the Simulator with no hardware.

// MARK: - Easing

@Suite("Easing curves")
struct EasingTests {

    @Test("Every curve is anchored at 0 and 1", arguments: Easing.allCases)
    func anchored(_ e: Easing) {
        #expect(abs(e.apply(0) - 0) < 1e-9)
        #expect(abs(e.apply(1) - 1) < 1e-9)
    }

    @Test("Curves clamp out-of-range progress")
    func clampsInput() {
        for e in Easing.allCases {
            #expect(e.apply(-0.5) == e.apply(0))
            #expect(e.apply(1.5) == e.apply(1))
        }
    }

    @Test("Linear is the identity")
    func linearIdentity() {
        for p in stride(from: 0.0, through: 1.0, by: 0.1) {
            #expect(abs(Easing.linear.apply(p) - p) < 1e-9)
        }
    }

    @Test("easeIn stays below linear in the middle, easeOut above")
    func easeInOutShape() {
        let m = 0.5
        #expect(Easing.easeIn.apply(m) < m)      // slow start
        #expect(Easing.easeOut.apply(m) > m)     // fast start, slow finish
        // Smoothstep passes through 0.5 at midpoint.
        #expect(abs(Easing.easeInOut.apply(m) - 0.5) < 1e-9)
    }

    @Test("All curves are monotonic non-decreasing")
    func monotonic() {
        for e in Easing.allCases {
            var last = -Double.infinity
            for i in 0...100 {
                let v = e.apply(Double(i) / 100)
                #expect(v >= last - 1e-9)
                last = v
            }
        }
    }
}

// MARK: - RigPose

@Suite("RigPose clamping & interpolation")
struct RigPoseTests {

    @Test("Clamp respects soft limits")
    func clampLimits() {
        var p = RigPose(pan: 10, tilt: -10, zoom: 99)
        p.clamp()
        #expect(p.pan == RigPose.panLimit)
        #expect(p.tilt == -RigPose.tiltLimit)
        #expect(p.zoom == RigPose.zoomRange.upperBound)

        var q = RigPose(pan: -10, tilt: 10, zoom: -5)
        q.clamp()
        #expect(q.pan == -RigPose.panLimit)
        #expect(q.tilt == RigPose.tiltLimit)
        #expect(q.zoom == RigPose.zoomRange.lowerBound)
    }

    @Test("A pose within limits is unchanged by clamp")
    func withinLimits() {
        let p = RigPose(pan: 0.2, tilt: -0.1, zoom: 2.0)
        #expect(p.isWithinLimits)
        #expect(p.clamped() == p)
    }

    @Test("lerp endpoints are exact")
    func lerpEndpoints() {
        let a = RigPose(pan: -0.4, tilt: 0.1, zoom: 1.0)
        let b = RigPose(pan: 0.4, tilt: -0.2, zoom: 3.0)
        #expect(a.lerp(to: b, t: 0) == a)
        #expect(a.lerp(to: b, t: 1) == b)
    }

    @Test("lerp midpoint is the average")
    func lerpMid() {
        let a = RigPose(pan: 0, tilt: 0, zoom: 1)
        let b = RigPose(pan: 1, tilt: 0.4, zoom: 3)
        let m = a.lerp(to: b, t: 0.5)
        #expect(abs(m.pan - 0.5) < 1e-9)
        #expect(abs(m.tilt - 0.2) < 1e-9)
        #expect(abs(m.zoom - 2.0) < 1e-9)
    }

    @Test("lerp clamps t")
    func lerpClampT() {
        let a = RigPose(pan: 0, tilt: 0, zoom: 1)
        let b = RigPose(pan: 1, tilt: 0, zoom: 1)
        #expect(a.lerp(to: b, t: -1) == a)
        #expect(a.lerp(to: b, t: 2) == b)
    }

    @Test("Degree conversion is correct")
    func degrees() {
        let p = RigPose(pan: .pi / 4, tilt: -.pi / 6, zoom: 1)
        #expect(abs(p.panDegrees - 45) < 1e-6)
        #expect(abs(p.tiltDegrees - (-30)) < 1e-6)
    }
}

// MARK: - CameraMove frame math

@Suite("CameraMove interpolation across N frames")
struct CameraMoveFrameTests {

    private func move(frames: Int, easing: Easing = .linear) -> CameraMove {
        CameraMove(
            name: "T",
            start: RigPose(pan: -0.5, tilt: -0.2, zoom: 1.0),
            end: RigPose(pan: 0.5, tilt: 0.2, zoom: 2.0),
            frameCount: frames,
            easing: easing
        )
    }

    @Test("N frames produce N poses")
    func poseCount() {
        #expect(move(frames: 24).poses().count == 24)
        #expect(move(frames: 48).poses().count == 48)
    }

    @Test("frameCount is clamped to at least 2")
    func minFrames() {
        let m = move(frames: 1)
        #expect(m.frameCount == 2)
        #expect(m.poses().count == 2)
    }

    @Test("First frame is start, last frame is end (linear)")
    func endpointsMatch() {
        let m = move(frames: 24)
        #expect(m.pose(atFrame: 0) == m.start)
        #expect(m.pose(atFrame: 23) == m.end)
    }

    @Test("Linear progress is evenly spaced")
    func evenProgress() {
        let m = move(frames: 5) // progress 0, .25, .5, .75, 1
        let expected = [0.0, 0.25, 0.5, 0.75, 1.0]
        for i in 0..<5 {
            #expect(abs(m.linearProgress(atFrame: i) - expected[i]) < 1e-9)
        }
    }

    @Test("Frame index is clamped")
    func frameClamp() {
        let m = move(frames: 10)
        #expect(m.pose(atFrame: -5) == m.pose(atFrame: 0))
        #expect(m.pose(atFrame: 999) == m.pose(atFrame: 9))
    }

    @Test("Midpoint frame with easeInOut lands at geometric midpoint")
    func easeInOutMidpoint() {
        let m = move(frames: 3, easing: .easeInOut) // frames at progress 0, .5, 1
        let mid = m.pose(atFrame: 1)
        // smoothstep(0.5) == 0.5 → pan halfway between -0.5 and 0.5 == 0
        #expect(abs(mid.pan - 0) < 1e-9)
        #expect(abs(mid.zoom - 1.5) < 1e-9)
    }

    @Test("easeIn front-loads slowly: early frame closer to start than linear")
    func easeInSlowStart() {
        let lin = move(frames: 11, easing: .linear)
        let ein = move(frames: 11, easing: .easeIn)
        // At frame 2 (progress .2), easeIn should have moved less pan than linear.
        let linPan = lin.pose(atFrame: 2).pan - lin.start.pan
        let einPan = ein.pose(atFrame: 2).pan - ein.start.pan
        #expect(abs(einPan) < abs(linPan))
    }

    @Test("Frame deltas sum to the total travel")
    func deltasSum() {
        let m = move(frames: 24)
        let deltas = m.frameDeltas()
        #expect(deltas.count == 23)
        let panSum = deltas.reduce(0) { $0 + $1.pan }
        #expect(abs(panSum - (m.end.pan - m.start.pan)) < 1e-9)
        let tiltSum = deltas.reduce(0) { $0 + $1.tilt }
        #expect(abs(tiltSum - (m.end.tilt - m.start.tilt)) < 1e-9)
    }

    @Test("Linear deltas are uniform")
    func uniformLinearDeltas() {
        let m = move(frames: 5) // 4 steps
        let deltas = m.frameDeltas()
        let expectedStep = (m.end.pan - m.start.pan) / 4
        for d in deltas {
            #expect(abs(d.pan - expectedStep) < 1e-9)
        }
    }
}

// MARK: - Reverse / Mirror

@Suite("CameraMove reverse & mirror")
struct CameraMoveTransformTests {

    private let base = CameraMove(
        name: "Pano",
        start: RigPose(pan: -0.5, tilt: 0.1, zoom: 1.0),
        end: RigPose(pan: 0.5, tilt: -0.1, zoom: 2.0),
        frameCount: 24,
        easing: .easeIn
    )

    @Test("Reverse swaps start and end")
    func reverseSwaps() {
        let r = base.reversed()
        #expect(r.start == base.end)
        #expect(r.end == base.start)
        #expect(r.frameCount == base.frameCount)
    }

    @Test("Double reverse round-trips poses and name")
    func doubleReverse() {
        let rr = base.reversed().reversed()
        #expect(rr.start == base.start)
        #expect(rr.end == base.end)
        #expect(rr.name == base.name)
    }

    @Test("Mirror negates pan, preserves tilt and zoom")
    func mirrorNegatesPan() {
        let m = base.mirrored()
        #expect(abs(m.start.pan - (-base.start.pan)) < 1e-9)
        #expect(abs(m.end.pan - (-base.end.pan)) < 1e-9)
        #expect(m.start.tilt == base.start.tilt)
        #expect(m.end.zoom == base.end.zoom)
    }

    @Test("Double mirror round-trips poses and name")
    func doubleMirror() {
        let mm = base.mirrored().mirrored()
        #expect(mm.start == base.start)
        #expect(mm.end == base.end)
        #expect(mm.name == base.name)
    }

    @Test("Mirrored move's frame 0 pan is negated across the whole path")
    func mirrorPath() {
        let m = base.mirrored()
        for i in 0..<base.frameCount {
            #expect(abs(m.pose(atFrame: i).pan - (-base.pose(atFrame: i).pan)) < 1e-9)
        }
    }
}

// MARK: - Codable round-trip

@Suite("Codable round-trip")
struct CodableTests {

    @Test("A move survives encode → decode unchanged")
    func moveRoundTrip() throws {
        let m = CameraMove.sampleReveal()
        let data = try MoveLibrary.encoder.encode(m)
        let back = try MoveLibrary.decoder.decode(CameraMove.self, from: data)
        #expect(back.id == m.id)
        #expect(back.start == m.start)
        #expect(back.end == m.end)
        #expect(back.frameCount == m.frameCount)
        #expect(back.easing == m.easing)
        #expect(back.name == m.name)
    }

    @Test("An array of moves round-trips")
    func libraryRoundTrip() throws {
        let moves = [CameraMove.sampleReveal(), CameraMove.sampleParallax()]
        let data = try MoveLibrary.encoder.encode(moves)
        let back = try MoveLibrary.decoder.decode([CameraMove].self, from: data)
        #expect(back.count == 2)
        #expect(back[0].name == moves[0].name)
        #expect(back[1].end == moves[1].end)
    }

    @Test("RigPose alone round-trips")
    func poseRoundTrip() throws {
        let p = RigPose(pan: 0.33, tilt: -0.21, zoom: 2.75)
        let data = try JSONEncoder().encode(p)
        let back = try JSONDecoder().decode(RigPose.self, from: data)
        #expect(back == p)
    }
}

// MARK: - MoveLibrary mutations (in-memory)

@MainActor
@Suite("MoveLibrary mutations")
struct MoveLibraryTests {

    @Test("Add inserts at the front")
    func add() {
        let lib = MoveLibrary.makeInMemory()
        let a = CameraMove.sampleReveal()
        let b = CameraMove.sampleParallax()
        lib.add(a); lib.add(b)
        #expect(lib.moves.count == 2)
        #expect(lib.moves.first?.id == b.id)
    }

    @Test("Upsert replaces by id")
    func upsert() {
        let lib = MoveLibrary.makeInMemory(seed: [.sampleReveal()])
        var m = lib.moves[0]
        m.name = "Renommé"
        lib.upsert(m)
        #expect(lib.moves.count == 1)
        #expect(lib.moves[0].name == "Renommé")
    }

    @Test("Delete removes by id")
    func delete() {
        let a = CameraMove.sampleReveal()
        let lib = MoveLibrary.makeInMemory(seed: [a, .sampleParallax()])
        lib.delete(a)
        #expect(lib.moves.count == 1)
        #expect(!lib.moves.contains { $0.id == a.id })
    }
}
