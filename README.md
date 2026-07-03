# La Rampe — banc-moteur

**Programmable, repeatable camera moves for stop-motion.** The companion to Le Banc-titre.

La Rampe turns an iPhone/iPad + a **DockKit motorized pan/tilt stand** into a poor-man's
motion-control head. Keyframe a **START pose (A)** and an **END pose (B)**, tell it *"24 frames,"*
pick an easing curve, and it nudges the rig one micro-step per captured frame — buttery
dolly/pan/tilt across a stop-motion sequence, no $2 000 motion-control rig.

Native SwiftUI, iOS 17+, French-first (bilingual). A "motion-control desk" aesthetic: machined
panel, tungsten-amber A marker, cyan B marker and live reticle, a frame counter, and a pose scope
that plots the whole travel.

## What it does

1. **DockKit control** — connects to a `DockAccessory`, commands it to absolute pan/tilt angles,
   and offers a manual jog pad (2-axis drag + fine/coarse nudge). Degrades gracefully to a
   **simulated-rig** path when no accessory is connected, so it's fully usable and demoable
   without hardware.
2. **Keyframe a move** — capture START/END poses, choose frame count (12–96) and easing
   (linear / ease-in / ease-out / ease-in-out). The app computes the exact per-frame pose.
3. **Step-per-frame execution** — "advance one frame" moves the rig to the next interpolated pose
   and **settles** (waits for the motor + a stabilization delay), ready to capture. Plus a
   continuous **dry-run** preview of the whole move.
4. **Optional integrated capture** — a live `AVCaptureSession` preview + per-step shutter, so it
   can both MOVE and CAPTURE. Or use it purely as a motion controller beside Le Banc-titre.
5. **Moves library** — save / name / reload moves (Codable JSON). **Reverse** and **mirror** any
   move.
6. **Safety** — soft pan/tilt/zoom limits everywhere, and a "return to A / origine" home button.

## Architecture

- `Model/RigPose` — the atom: pan/tilt/zoom with soft limits, clamping, exact-endpoint lerp.
- `Model/Easing` — the four curves (all anchored at 0→1, monotonic).
- `Model/CameraMove` — **pure** frame math: `pose(atFrame:)`, `poses()`, `frameDeltas()`,
  `reversed()`, `mirrored()`. This is what the tests hammer.
- `Model/MoveLibrary` — Codable persistence in Application Support (in-memory mode for tests).
- `Dock/DockController` — defensive DockKit bridge; every call gated by `@available(iOS 17, *)`
  + a live-connection check. Uses the iOS-17 synchronous `setOrientation` and the iOS-18 async
  overload where available.
- `Engine/MotionEngine` — the desk brain: keyframing, step-per-frame, dry-run, home; drives both
  the real stand and the on-screen simulated rig.
- `Engine/CameraService` — optional capture; the session lives off the main actor in `CaptureRig`.
- `Views/*` — the desk: status strip, pose scope, jog pad, params, transport, library.

## Build & run

```bash
./gen.sh                       # regenerate LaRampe.xcodeproj from project.yml
./install-device.sh            # Release build → install to a connected iPhone/iPad
```

Simulator test + device compile check:

```bash
# Simulator build + unit tests (pure logic — no hardware needed)
xcodebuild -project LaRampe.xcodeproj -scheme LaRampe \
  -destination 'platform=iOS Simulator,name=iPhone 17' test

# Device compile check (catches DockKit device-only-framework errors the Simulator hides)
xcodebuild -project LaRampe.xcodeproj -scheme LaRampe \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

## Hardware note

DockKit motion control only runs on a **real device with a real DockKit motorized accessory**.
Everything else — the full desk UI, keyframing, the interpolation math, the simulated-rig
animation, save/load, reverse/mirror — runs on the Simulator and is covered by 31 unit tests.
