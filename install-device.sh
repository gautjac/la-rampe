#!/usr/bin/env bash
# Build La Rampe (Release) and install it to a connected iPhone/iPad.
#
# DockKit motion control and integrated camera capture ONLY function on a real device
# (and DockKit motion needs a real motorized DockKit accessory). The Simulator falls
# through to the simulated-rig path.
#
# Trap avoided: DerivedData is kept OUT of iCloud (this vault lives under ~/Claude, but
# builds still go to /tmp) so `codesign` never trips on iCloud extended attributes.
#
# Requirements: iPhone/iPad connected & unlocked, Developer Mode ON, this Mac trusted.
set -euo pipefail
cd "$(dirname "$0")"

DD="${LARAMPE_DD:-/tmp/la-rampe-rel-dd}"   # DerivedData outside iCloud

echo "==> Generating project…"
{ ./gen.sh >/dev/null 2>&1 || xcodegen generate >/dev/null; }

echo "==> Building Release for device…"
xcodebuild -project LaRampe.xcodeproj -scheme "LaRampe" \
  -configuration Release -destination 'generic/platform=iOS' \
  -allowProvisioningUpdates -derivedDataPath "$DD" build

APP="$DD/Build/Products/Release-iphoneos/LaRampe.app"
[[ -d "$APP" ]] || { echo "Build product not found at $APP" >&2; exit 1; }

# Pick the first connected iPhone OR iPad. Override with DEVICE=<name|udid>.
if [[ -n "${DEVICE:-}" ]]; then
  TARGET="$DEVICE"
else
  TARGET="$(xcrun devicectl list devices 2>/dev/null \
    | awk -F'  +' '/(iPhone|iPad)/ && /connected/ {print $3; exit}')"
fi
[[ -n "${TARGET:-}" ]] || {
  echo "No connected iPhone or iPad found." >&2
  echo "Connect & unlock the device, enable Developer Mode, and trust this Mac." >&2
  xcrun devicectl list devices 2>/dev/null >&2
  exit 1
}

echo "==> Installing to $TARGET …"
xcrun devicectl device uninstall app --device "$TARGET" app.atelier.larampe >/dev/null 2>&1 || true
xcrun devicectl device install app --device "$TARGET" "$APP"

echo
echo "==> La Rampe (Release) installed. Open it on the device."
echo "    Connect a DockKit motorized stand to drive real motion control; without one,"
echo "    the app runs the simulated-rig path (still fully usable for planning moves)."
