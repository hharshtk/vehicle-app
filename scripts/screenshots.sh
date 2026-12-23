#!/bin/bash
# Takes light and dark screenshots of the debug app. Usage: scripts/screenshots.sh <output folder>
# Set SIMULATOR to use another device, and DISPLAY_ID for one with two displays, such as iPhone Duo
# (1 is the outer one; it starts folded). A simulator this script starts is shut down again.
set -euo pipefail
source "$(dirname "$0")/env.sh"

out="${1:?Give an output folder}"
mkdir -p "$out"
app="$BUILD/DerivedData/Build/Products/Debug-iphonesimulator/VehicleApp.app"
bundle="$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")"

device="$(xcrun simctl list devices available | grep -F "    $SIMULATOR (" | head -1 | grep -Eo '[0-9A-F-]{36}')"
if ! xcrun simctl list devices booted | grep -q "$device"; then
  xcrun simctl boot "$device"
  trap 'xcrun simctl shutdown "$device"' EXIT
fi
xcrun simctl bootstatus "$device" > /dev/null
xcrun simctl install "$device" "$app"

shoot() { # name, seconds until the screen is ready, then launch arguments
  local name="$1" wait="$2"; shift 2
  xcrun simctl launch --terminate-running-process "$device" "$bundle" "$@" > /dev/null
  sleep "$wait"
  local message
  message="$(xcrun simctl io "$device" screenshot ${DISPLAY_ID:+--display=$DISPLAY_ID} "$out/$name.png" 2>&1)" || {
    echo "✗ $SIMULATOR, $name: $message"
    exit 1
  }
}

for appearance in light dark; do
  xcrun simctl ui "$device" appearance "$appearance"
  shoot "checks-$appearance" 5 -debugTab checks
  shoot "colours-$appearance" 2 -debugTab tokens
  shoot "categories-$appearance" 2 -debugTab tokens -debugSection categories
  shoot "motion-$appearance" 2 -debugTab tokens -debugSection motion
done
xcrun simctl ui "$device" content_size accessibility-extra-extra-extra-large
shoot "checks-largest-text" 5 -debugTab checks
xcrun simctl ui "$device" content_size large
xcrun simctl ui "$device" appearance light
echo "✓ Screenshots in $out"
