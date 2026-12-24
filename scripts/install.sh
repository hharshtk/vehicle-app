#!/bin/bash
# Builds the app, installs it on the iPhone over the old version and opens it. The entries on the phone stay.
# Usage: scripts/install.sh
# The iPhone must be unlocked, and on the same Wi-Fi as this Mac or plugged in. With several iPhones, IPHONE=<device ID> picks one.
set -euo pipefail
source "$(dirname "$0")/env.sh"

app="$BUILD/DerivedData/Build/Products/Debug-iphoneos/VehicleApp.app"
log="$BUILD/install.log"

if [ -z "${IPHONE:-}" ]; then
  xcrun devicectl list devices --json-output "$BUILD/devices.json" > /dev/null 2>&1 || true
  IPHONE="$(jq -r '[.result.devices[] | select(.hardwareProperties.reality == "physical" and .hardwareProperties.deviceType == "iPhone"
    and .connectionProperties.pairingState == "paired").hardwareProperties.udid][0] // empty' "$BUILD/devices.json")"
fi
if [ -z "$IPHONE" ]; then
  echo "✗ No iPhone found. Unlock it, then plug it in or put it on the same Wi-Fi as this Mac."
  exit 1
fi

echo "Building. This takes about a minute after a change."
if ! xcodebuild -project "$ROOT/VehicleApp.xcodeproj" -scheme VehicleApp -configuration Debug -destination "id=$IPHONE" \
  -derivedDataPath "$BUILD/DerivedData" -skipMacroValidation -onlyUsePackageVersionsFromResolvedFile -skipPackageUpdates \
  -allowProvisioningUpdates build > "$log" 2>&1; then
  echo "✗ Build: see $log"
  grep -E "error:" "$log" | sort -u | head -20
  exit 1
fi

echo "Installing."
installed=0
for _ in 1 2 3; do # The first connection to the phone sometimes fails.
  if xcrun devicectl device install app --device "$IPHONE" --timeout 120 "$app" > "$log" 2>&1; then installed=1; break; fi
  sleep 3
done
if [ $installed = 0 ]; then
  echo "✗ Not installed: see $log. Unlock the iPhone, keep it near this Mac and try again."
  exit 1
fi
expires="$(security cms -D -i "$app/embedded.mobileprovision" 2> /dev/null | plutil -extract ExpirationDate raw -)"
echo "✓ Installed. It opens until $(date -r "$(date -j -u -f "%Y-%m-%dT%H:%M:%SZ" "$expires" +%s)" "+%-d %B, %H:%M"); after that, run this again."

if xcrun devicectl device process launch --device "$IPHONE" "$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")" > "$log" 2>&1; then
  echo "✓ The app is open on the iPhone."
elif grep -q "explicitly trusted" "$log"; then
  echo "! One step left, on the iPhone: Settings → General → VPN & Device Management → your Apple account → Trust. Then open the app."
elif grep -qi "locked" "$log"; then
  echo "! The iPhone is locked. Unlock it and open the app."
else
  echo "! It did not open by itself: see $log. Open it from the Home Screen."
fi
