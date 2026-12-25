#!/bin/bash
# Builds the app for the simulator. Usage: scripts/build.sh [Debug|Release]
set -euo pipefail
source "$(dirname "$0")/env.sh"

configuration="${1:-Debug}"
log="$BUILD/build-$configuration.log"
# Skipping macro validation accepts the macros in SQLiteData, which is pinned to an exact version.
if xcodebuild -project "$ROOT/VehicleApp.xcodeproj" -scheme VehicleApp -configuration "$configuration" \
  -destination "generic/platform=iOS Simulator" -derivedDataPath "$BUILD/DerivedData" \
  -skipMacroValidation -onlyUsePackageVersionsFromResolvedFile -skipPackageUpdates ARCHS=arm64 build > "$log" 2>&1; then
  echo "✓ $configuration build, $(grep -c 'warning:' "$log" || true) warnings"
  if [ "$configuration" = Release ]; then
    # Made-up entries and Developer Tools are for debug builds only.
    app="$BUILD/DerivedData/Build/Products/Release-iphonesimulator/VehicleApp.app"
    if grep -rlaE "FixtureScenario|FixtureBuilder|TestGarage|DeveloperToolsView|Old Faithful" "$app"; then
      echo "✗ The files above have development code in them."
      exit 1
    fi
    echo "✓ No development code in it"
  fi
else
  echo "✗ $configuration build: see $log"
  grep -E "error:" "$log" | sort -u | head -20
  exit 1
fi
