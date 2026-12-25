# Odofill: rules for every session

iPhone app that tracks fuel, mileage, services, documents and recurring payments for any vehicle.
Promise: **"Log a fill-up in ten seconds, and enjoy doing it."** When a decision is unclear, choose what keeps that promise.

- `docs/SPEC.md` is the owner's full brief, word for word. Read the relevant section before working on an area. Do not edit it.
- `PLAN.md` holds the structure, decisions and milestones. The owner approved it on 23 December 2026 with every recommendation in section 1, so those are settled. Where they differ from the brief, PLAN.md wins.

## How to work

1. One milestone at a time, in the order in the brief. After each: run the tests, take light and dark simulator screenshots, commit, write a short report (built, tested, not tested, differences from the brief), then stop for review.
2. Check every Apple API against current documentation or the installed SDK before using it. If one is missing or changed, say so and use the closest supported one. Never invent an API.
3. Write calculation tests before calculation code.
4. No placeholder features. A button that does nothing does not ship.
5. No third-party package beyond those in the brief's Stack section without asking.
6. Build nothing from the brief's "Later" column, and do not block it either.
7. The app is called Odofill (chosen by the owner on 25 December 2026). Ask the owner for: bundle ID, team ID, prices, 3D and illustration assets, translations, policy and support URLs. Until then use `[BUNDLE_ID]`.

## Commands

- `scripts/test.sh` runs every package's tests at the same time, on the Mac. A few seconds.
- `scripts/test-app.sh [UITests/ClassName]` runs the view model and screen tests on two simulators at the same time, then shuts down the ones it started (`KEEP=1` leaves them on). A few minutes.
- `scripts/build.sh [Debug|Release]` builds the app for the simulator. Run one at a time: they share a build folder. Release treats warnings as errors.
- `scripts/install.sh` builds the app, installs it over the old version on the owner's iPhone and opens it. Never uninstall the app: that erases the owner's entries.
- `scripts/screenshots.sh <folder>` takes light, dark and largest-text screenshots. `SIMULATOR="iPhone Duo"` picks another device. Leave simulators the owner has running alone.
  `GARAGE=overdue` takes them of another scenario.
- `cd Packages/Garage3D && RENDER_TO=<folder> swift test --filter gallery` draws the 3D vehicle from every side and in every paint, on the Mac in seconds. Look at these before a simulator.
- Logs go to `build/`, which git ignores.
- The app name, bundle ID and team ID live only in `Config/App.xcconfig`.

## Toolchain

- `xcode-select` points at the Command Line Tools. Use `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` in commands. Do not change the system setting.
- iOS 27 SDK, minimum iOS 26, Swift 6 language mode with strict concurrency.
- Command-line builds with SQLiteData need `-skipMacroValidation`. Do not override `IPHONEOS_DEPLOYMENT_TARGET` on the command line: it applies to dependencies too and breaks swift-perception.
- For quick simulator builds, build arm64 only and reuse derived data. Run independent test suites in parallel.

## Architecture

- `VehicleCore`: models, units, all calculations. Foundation only; never import SwiftUI, UIKit or another Apple UI framework.
- `VehicleData`: database, migrations, sync, import and export. The only module that imports SQLiteData.
- `DesignSystem`, `Garage3D` (behind `VehicleStage`, with a 2D fallback), `Features` (one folder per screen). App and widget targets are thin shells.
- 3D vehicles are built in Swift: one smooth `Solid` per body type, then windows, lamps and gaps are cut out of it. At most 60,000 triangles. A `Car_<bodytype>.usdz` in the app with the part names of the asset contract replaces a built model by itself.
- `RealityView` cannot be paused, so `Studio` uses `RealityRenderer` and draws one picture per call. Keep it that way. RealityKit materials can only be made on the main thread.
- In Garage a car stands at the right edge beside the figures, front to the left and a little more than half of it on screen; a motorcycle or scooter stays whole in the right half. A tap brings the vehicle to the middle, where it can be turned and zoomed. `StageView` always has the same size and is only scaled, so the move needs no new drawing: never animate the size of a `ModelStage`.
- The number plate shows the registration. It never leaves the app: not in notifications, widgets, logs or shared images.
- Views never calculate mileage or cost. Use `@Observable` view models. Inject clock, locale and calendar.
- No database work on the main thread. No Lottie, no SceneKit. Rive only if the owner supplies `.riv` files.

## Data

- Keep what the user typed (value and unit) plus a canonical value: km, litres, kg for CNG, kWh. Never show a converted value in place of the typed one.
- Money is integer minor units plus an ISO 4217 code, with 0, 2 or 3 decimals. Never add different currencies. Unit prices are `Decimal` with at least 3 decimals. No floating point for stored values.
- Every record has a UUID, `createdAt`, `updatedAt` and `deletedAt`. The JSON export is always complete.
- A backup (Settings, `GarageBackup`) leaves out deleted records, so it must not link to one either: a new phone refuses the whole file. `withoutLooseEnds` cuts such links; extend it with every new link between records or kind of photo owner. A restore merges by ID: newer entries stay, changed ones go back.
- Sync limits: no unique constraints except the primary key, no compound keys, foreign keys use only CASCADE, SET NULL or SET DEFAULT, new columns are optional or `NOT NULL ON CONFLICT REPLACE DEFAULT …`, and nothing is renamed or removed after release.
- Never edit a migration that has shipped; add a new one. `v1`, `v2` and `v3` have shipped: the owner's iPhone holds real entries in them. `UpdateTests` opens files written by those versions, and installs always update the app in place, never delete it. `SchemaTests` checks the sync rules. Tests that build a `SyncEngine` need a database file, because in-memory databases share one bookkeeping database.
- `OdometerReading` stores only manual readings and odometer replacements. Other readings stay on their entry, and `OdometerTimeline` joins them.
- `station` is the name of a pump or charger and `stationPlaceID` its Apple Maps place ID. Save no coordinates, addresses or other map data: Apple's terms exempt only the place ID. Names and IDs of stations never go into notifications, widgets or logs.
- The map is behind `StationSearch` and `LocationSource`. Debug builds with `-garage sample` use fixed pumps; `-pumps live` asks Apple Maps and `-location live` asks iOS. Ask for the location only when the map opens. `MKLocalPointsOfInterestRequest` finds places only about 1.2 km around the middle of its region, so `AppleStationSearch` also searches in words, in quarters where 25 results are not enough.
- `PaymentRecord` IDs are derived from the payment and period, and those of a `LoanEntry` instalment from the loan and month. Do not make them random.
- SQLiteData erases local data on iCloud sign-out unless a `SyncEngineDelegate` overrides it. Always override it.
- Odometer readings rise with their dates. On a conflict, explain it and offer "Fix the reading" or "Odometer was replaced".
- `Loan` and `LoanEntry` arrived with migration `v3`. A backup is version 2 only when it has a loan, so older versions of the app can still read the others.
- Delete shows Undo for 5 seconds. Deleting a vehicle asks first and suggests archiving.
- Document numbers are masked on screen and never appear in notifications, widgets or logs.

## Made-up entries

- `GarageFixtures` (a target in `Packages/VehicleCore`, Foundation only) makes every made-up garage: `FixtureScenario.overdue.make(options)`. The options are the moment, the region and a seed; the same ones always give the same records and IDs.
- A new scenario is a `static let` in `GarageFixtures/Scenarios`, listed in `FixtureScenario.all`. Developer Tools, `-garage <id>`, previews and the tests that check every scenario then have it. Build it only with the methods of `FixtureBuilder`: a `UUID()` or `Date()` of your own would differ each time.
- `Fixture.problems()` finds broken links, readings that fall, wrong totals and dates in the future. A scenario that needs a mistake names it in `expectedProblems`.
- Use it as `GaragePreview(.overdue) { DueView() }` in previews, `GarageModel.fixture(.overdue)` in `FeaturesTests`, `app.launch(garage: "overdue")` in UI tests, and Settings, Developer Tools by hand. `sample` is the one for screenshots, so keep its figures.
- Developer Tools fill the test garage: `TestGarage`, a second `GarageModel` with its own file, preferences and silent reminders. The owner's iPhone runs debug builds with real entries, so development code must never write to `Garage/garage.sqlite`.
- Everything here is inside `#if DEBUG`. `scripts/build.sh Release` fails if any of it is in the app.

## Calculations

Screens ask `VehicleAnalysis` in `VehicleCore` for every figure.

1. Mileage is measured only between two full fills. For electric vehicles "full" means charged to the owner's usual level. Fuel = every fill after the first full one, up to and including the second.
2. Partial fills add to the open segment and never give a figure themselves.
3. `missedPrevious` cancels the mileage of its segment. If that entry is full, a new segment starts there.
4. Average = total distance ÷ total fuel over valid segments. Never average the individual figures.
5. Before the second full fill, say one more full tank is needed. Never show 0 or a guess.
6. Two energy sources: show energy cost per km and total spend, not mileage per fuel.
7. Fuel cost per km uses valid segments only. Running cost per km = all spending in the period ÷ its distance, leaving out the first fill of each fuel. Only the vehicle's own currency counts; the rest is listed as excluded. Odometer values at month boundaries are estimated between readings, never past the last one.
8. Fill entry: any two of quantity, price and total. The last two edited win; mark the third as calculated.
9. Daily distance uses readings from the past 90 days that are at least 14 days apart. Otherwise use expected monthly distance ÷ 30.4.
10. Service is due at the earlier of date or distance. Label every predicted date "estimated".
11. Recurring dates clamp to short months, then return to the anchor day.
12. L/100 km is better when lower. Trends, arrows and "best tank" must respect that.
13. The Log opens on Journey (`Journey` in `VehicleCore`): one vehicle, the one on stage, from refill to refill. It takes mileage and cost from the segments of `MileageReport` and never works them out again. A leg without a trustworthy figure says why (`Journey.Gap`) and its line is dashed when something is missing. Both readings of an odometer conflict count as doubtful. A tank is compared with up to five tanks before it, and only a change of 5% or more is shown. A filter hides rows and never changes figures: two refills with a hidden one between them have no leg, and the months go. The distance of a month is the estimate Stats uses.
14. A loan is kept apart: `Loan` and `LoanEntry` are no expenses, so an instalment never reaches spending, Stats, the Log or cost per km. Say so where a total could be misread. Screens ask `LoanReport` for every figure. Interest is counted by the month in whole minor units, so what is left is an estimate until a `balance` entry matches it with the bank. An automatic instalment counts as paid on its day, is never overdue, shows in Due without a button and is left out of "Next due" in Garage. `LoanWords` says EMI in India and its neighbours and "payment" elsewhere.

The required test cases are in the brief under "Calculation rules". All of them must stay green.

## Design and motion

- The vehicle is the interface; its paint colour is the accent, adjusted to 4.5:1 against the card. White, black and silver vehicles use the text colour. Colour values are in the brief.
- One hero per screen. Numbers first. Playful after a task, calm during it.
- System navigation, sheets and Liquid Glass bars. No glass on content cards, no decorative gradients.
- System font and Dynamic Type styles only, no fixed sizes. Large numbers: expanded width, semibold, monospaced digits.
- Spacing 4, 8, 12, 16, 24, 32. Radius 20 for cards, 12 for controls. Touch targets at least 44 × 44 pt: only a button's label takes touches, so use `.buttonStyle(.quiet)` for words or icons on their own; `TouchTargetTests` checks every button. No hard-coded screen widths.
- Motion tokens: `tap` snappy 0.20 s, `move` smooth 0.35 s, `play` bouncy 0.50 s (rewards only), `count` ease-out 0.60 s, `stage` spring 0.55 s (the garage vehicle coming forward).
- Every animation can be interrupted, never blocks input and has a Reduce Motion version. Do not animate blur, or layout on large lists. Stop continuous drawing in the background, under a sheet or in Low Power Mode.
- Journey rows are told apart by colour, size and symbol together: `Palette.fuel` for refills, `Palette.distance` for drives, `Palette.expense` for the rest. Rows are not cards: a drive shows distance, time, odometer from and to, and one line on efficiency. A tap opens cost, the full comparison and explanations on the only tinted surface. Fill-ups take two lines, other entries one, and each month one line of totals. Better efficiency is `good`; worse stays neutral, because orange means fuel and red means errors. Every number has a label or reads as a phrase, and an opened comparison names what it is compared with. A swipe in the journey must not use the destructive role: the list removes that row by itself, a refill takes its leg with it, and the app crashes.
- Never use colour or animation alone to carry information.
- Every screen has loading, empty, error and long-text states.

## Words, languages and accessibility

- Short and friendly, with real numbers: "Insurance ends in 12 days". No guilt or fake urgency. Buttons match results: Save fill-up, then "Fill-up saved".
- All text goes in String Catalogs with plural rules and translator comments. Allow 40% longer text and right-to-left layout. Use system formatters and accept comma or point as the decimal separator.
- Every flow works with VoiceOver, the largest Dynamic Type size, Reduce Motion, Increase Contrast and Reduce Transparency.

## Privacy and payments

- No account, ads, analytics or tracking. Receipts are scanned on the device.
- Ask for a permission only at the moment of use. The app works fully without notifications, camera or location.
- Logging, reminders and export are never locked behind Pro. When Pro ends, nothing is deleted and everything stays readable and exportable.
- Always show StoreKit's localised price. No paywall on first launch.
- No maker names, logos or real car shapes in bundled content. Do not download car models.

## Quality bar

- Usable in under 1 second with 10 vehicles and 5,000 entries. No crashes, no compiler warnings.
- 120 fps on ProMotion iPhones and a steady 60 fps on iPhone 11, measured with Instruments on a device.
