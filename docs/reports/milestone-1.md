# Milestone 1: Foundation

23 December 2026. Screenshots are in [milestone-1/](milestone-1/).

**Result:** done, except the live two-phone sync trial, which needs an Apple team ID.

## Built

- **VehicleCore:** models, units, money and every calculation, using only Foundation.
- **VehicleData:** the database with its first migration, saving, Undo and clean-up of old deletions.
- **DesignSystem:** colours, accents from paint, type, spacing, motion and haptic tokens, and category symbols.
- **App:** a debug build with two tabs. *Checks* saves an example vehicle to a file, reopens it and compares the results. *Tokens* shows the design system in light and dark.
- **Scripts:** `scripts/test.sh`, `scripts/build.sh` and `scripts/screenshots.sh`.

## Tested

| Check | Result |
| --- | --- |
| Required cases from the brief | All 11 pass |
| All tests | 96 pass on the Mac. The same tests pass on an iOS 27.3 simulator, except the symbol-name check, which runs only on the Mac |
| Do the tests catch mistakes? | Six rules were broken on purpose, and each was caught |
| 10 vehicles with 5,000 fill-ups | Loaded and calculated in about 0.2 s in a debug build on the simulator |
| Sync rules | SQLiteData's sync engine accepts every table, using its built-in mock instead of iCloud |
| Release build | No compiler warnings. Xcode prints one notice that the app has no Siri actions yet |
| Text colours | All reach 4.5:1, and so does the accent for a wide sample of paint colours |
| Layout | iPhone 18 Pro, the largest text size, and iPhone Duo folded |

## Not tested

- iOS 26. The app is built for it, but no iOS 26 simulator is installed. Planned for milestone 2.
- A real iPhone, so launch time, frame rate and the feel of haptics are not measured.
- Real iCloud sync.
- iPhone Duo unfolded. I found no command to unfold the simulator.
- VoiceOver. It will be tested on the real screens.

## Different from the brief or plan

- **The Garage3D module is not created yet.** It would be empty now. It starts in milestone 2 with the 2D vehicles.
- **Colours for tax, tolls, parking, fines and custom categories** are not in the brief. Tax uses the documents colour, and the rest use the neutral secondary colour.
- **A paint counts as "no colour"** when its hue is very weak, so grey follows the same rule as white, black and silver.
- **The 14 paint colours** are my suggestions. Change them in `Palette.swift`.
- **A temporary bundle ID**, `com.example.vehicleapp`, is used because `[BUNDLE_ID]` is not a valid identifier. It is set in `Config/App.xcconfig`.
