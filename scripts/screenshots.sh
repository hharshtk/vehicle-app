#!/bin/bash
# Takes screenshots of the debug app with the sample garage, several at a time.
# Usage: scripts/screenshots.sh <output folder> [name ...]      With no names, every screen below.
# log is the journey and raw-log the plain list. explore is the garage with the vehicle in front.
# stats@0.5 starts the page halfway down, and @1 at its end. open-document, open-plan and open-payment show details.
# stations is the map of pumps, and picker the same from a fill-up. ARGS adds launch arguments, such as
# ARGS="-select Hill" (a chosen pump), "-pumps none|offline|slow|long" or "-location refused|approximate|unavailable".
# APPEARANCE is light, dark or both (default). TAG goes into the file names. SIZE is a text size such as accessibility-extra-extra-extra-large.
# SIMULATOR picks a device, and DISPLAY_ID one of two displays, such as on iPhone Duo (1 is the outer one).
# GARAGE picks another scenario than sample, such as overdue or history, and SEED other figures for it.
# A simulator this script starts is shut down again, unless KEEP=1.
set -euo pipefail
source "$(dirname "$0")/env.sh"

out="${1:?Give an output folder}"; shift
mkdir -p "$out"
garage="${GARAGE:-sample}${SEED:+ -seed $SEED}"
app="$BUILD/DerivedData/Build/Products/Debug-iphonesimulator/VehicleApp.app"
bundle="$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")"

arguments() {
  local screen="${1%@*}"
  case "$screen" in
    first-run) echo "-garage empty" ;;
    garage) echo "-garage $garage" ;;
    explore) echo "-garage $garage -explore YES" ;;
    garage-*) echo "-garage $garage -vehicle ${screen#garage-}" ;;
    log | stats | due) echo "-garage $garage -tab $screen" ;;
    raw-log) echo "-garage $garage -tab log -log raw" ;;
    open-*) echo "-garage $garage -tab due -open ${screen#open-}" ;;
    picker) echo "-garage $garage -sheet fuel -choosing YES" ;;
    *) echo "-garage $garage -sheet $screen" ;;
  esac
  [ "$screen" = "$1" ] || echo "-scroll ${1#*@}"
}
[ $# -gt 0 ] || set -- first-run garage log raw-log stats due fuel stations picker service expense payment odometer settings vehicle newVehicle detail edit

device="$(xcrun simctl list devices available | grep -F "    $SIMULATOR (" | head -1 | grep -Eo '[0-9A-F-]{36}')"
if ! xcrun simctl list devices booted | grep -q "$device"; then
  xcrun simctl boot "$device"
  [ "${KEEP:-0}" = 1 ] || trap 'xcrun simctl shutdown "$device"' EXIT
fi
xcrun simctl bootstatus "$device" > /dev/null
xcrun simctl install "$device" "$app"
xcrun simctl status_bar "$device" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
[ -z "${SIZE:-}" ] || xcrun simctl ui "$device" content_size "$SIZE"

# The first launch after installing is slower than the rest.
xcrun simctl launch --terminate-running-process "$device" "$bundle" -garage sample -tab stats > /dev/null
sleep 4

shoot() {
  local file="$out/$1${TAG:+-$TAG}-$2${SIZE:+-largest}.png" message
  message="$(xcrun simctl io "$device" screenshot ${DISPLAY_ID:+--display=$DISPLAY_ID} "$file" 2>&1)" || {
    echo "✗ $SIMULATOR, $1: $message"
    exit 1
  }
}

now=light
[ "${APPEARANCE:-both}" = both ] || now="$APPEARANCE"
xcrun simctl ui "$device" appearance "$now"
for name in "$@"; do
  # shellcheck disable=SC2046
  xcrun simctl launch --terminate-running-process "$device" "$bundle" $(arguments "$name") ${ARGS:-} > /dev/null
  sleep "${WAIT:-2.5}"
  shoot "$name" "$now"
  if [ "${APPEARANCE:-both}" = both ]; then
    # The open app switches by itself, so one launch gives both pictures.
    [ "$now" = light ] && now=dark || now=light
    xcrun simctl ui "$device" appearance "$now"
    sleep 1
    shoot "$name" "$now"
  fi
done
xcrun simctl terminate "$device" "$bundle" 2> /dev/null || true
xcrun simctl ui "$device" content_size large
xcrun simctl ui "$device" appearance light
xcrun simctl status_bar "$device" clear
echo "✓ Screenshots in $out"
