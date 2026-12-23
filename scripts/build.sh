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
else
  echo "✗ $configuration build: see $log"
  grep -E "error:" "$log" | sort -u | head -20
  exit 1
fi
