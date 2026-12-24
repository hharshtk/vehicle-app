#!/bin/bash
# Runs the tests that need a simulator: view models and UI, on two simulators at the same time.
# Usage: scripts/test-app.sh [FeaturesTests | UITests | UITests/ClassName]
# UI_SIMULATOR picks the second device. Simulators this script starts are shut down again, unless KEEP=1.
set -euo pipefail
source "$(dirname "$0")/env.sh"

ui_simulator="${UI_SIMULATOR:-iPhone 18 Pro Max}"
common=(-project "$ROOT/VehicleApp.xcodeproj" -scheme VehicleApp -derivedDataPath "$BUILD/DerivedData" -skipMacroValidation
  -onlyUsePackageVersionsFromResolvedFile -skipPackageUpdates ARCHS=arm64)

if ! xcodebuild "${common[@]}" -destination "generic/platform=iOS Simulator" build-for-testing > "$BUILD/test-app-build.log" 2>&1; then
  echo "✗ Build: see $BUILD/test-app-build.log"
  grep -E "error:" "$BUILD/test-app-build.log" | sort -u | head -20
  exit 1
fi

run() { # simulator, name, then which tests in xcodebuild's words
  local simulator="$1" name="$2"; shift 2
  local log="$BUILD/test-$name.log" results="$BUILD/test-$name.xcresult" device started=0 status=0
  device="$(xcrun simctl list devices available | grep -F "    $simulator (" | head -1 | grep -Eo '[0-9A-F-]{36}')"
  xcrun simctl list devices booted | grep -q "$device" || started=1
  # Starts it if needed and waits until it is ready. Tests that begin earlier can hang for minutes.
  xcrun simctl bootstatus "$device" -b > /dev/null
  rm -rf "$results"
  xcodebuild "${common[@]}" -destination "platform=iOS Simulator,id=$device" -resultBundlePath "$results" "$@" \
    -collect-test-diagnostics never test-without-building > "$log" 2>&1 || status=1
  if [ $status = 0 ]; then
    echo "✓ $name: $(xcrun xcresulttool get test-results summary --path "$results" | plutil -extract passedTests raw -) passed"
  else
    echo "✗ $name: see $log"
    grep -E "error:|✘ |^Test Case .*failed|encountered an error" "$log" | sort -u | head -30
  fi
  [ $started = 0 ] || [ "${KEEP:-0}" = 1 ] || xcrun simctl shutdown "$device"
  return $status
}

if [ $# -gt 0 ]; then
  case "$1" in UITests*) run "$ui_simulator" UITests -only-testing:"$1" ;; *) run "$SIMULATOR" FeaturesTests -only-testing:"$1" ;; esac
  exit
fi
# The view models take seconds, so their simulator also takes a UI test class that is on its own.
run "$SIMULATOR" FeaturesTests -only-testing:FeaturesTests -only-testing:UITests/TouchTargetTests & features=$!
run "$ui_simulator" UITests -only-testing:UITests -skip-testing:UITests/TouchTargetTests & ui=$!
failed=0
wait $features || failed=1
wait $ui || failed=1
exit $failed
