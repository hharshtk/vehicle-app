#!/bin/bash
# Runs every package's tests at the same time, on this Mac. Fails if any test fails.
set -euo pipefail
source "$(dirname "$0")/env.sh"

packages=(VehicleCore VehicleData DesignSystem Garage3D)
pids=()
for package in "${packages[@]}"; do
  # Use the locked versions, so nothing waits for the network or the shared package cache.
  locked=()
  [ -f "$ROOT/Packages/$package/Package.resolved" ] && locked=(--force-resolved-versions --skip-update)
  (cd "$ROOT/Packages/$package" && swift test ${locked[@]+"${locked[@]}"}) > "$BUILD/test-$package.log" 2>&1 &
  pids+=($!)
done

failed=0
for i in "${!packages[@]}"; do
  log="$BUILD/test-${packages[$i]}.log"
  if wait "${pids[$i]}"; then
    echo "✓ ${packages[$i]}: $(grep -Eo 'Test run with [0-9]+' "$log" | awk '{ n += $4 } END { print n }') tests passed"
  else
    failed=1
    echo "✗ ${packages[$i]}: see $log"
    grep -E "error:|✘" "$log" | head -20 || true
  fi
done
exit $failed
