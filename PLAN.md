# Plan: Odofill for iPhone

Status: **approved on 23 December 2026, with every recommendation in section 1.** The iOS 26 simulator download is left until milestone 2. The live sync trial waits for an Apple team ID.
The full brief is in [docs/SPEC.md](docs/SPEC.md). Standing rules for every session are in [CLAUDE.md](CLAUDE.md).

## 1. Decisions for you

These are the places where the brief is unclear, contradicts itself or would not work as written. Each has a recommendation. Reply "go with the recommendations", or list the numbers you want changed.

### Needed before milestone 1 (they change the database or the maths)

| # | Problem | Recommendation |
| --- | --- | --- |
| 1 | **Running cost contradicts its own test.** Rule 7 says "all spending in a period ÷ distance". The test expects 11.05 per km, which only works if the first fill is left out. Counting a 40 L first fill would give 15.26. | Leave out the opening fill. It replaces fuel burnt before tracking began. It still counts in total spend. For months, estimate the odometer at each month boundary from the readings on either side, and never project past the last reading. |
| 2 | **"Odometer was replaced" has nowhere to be stored.** Without it, every distance after the change is wrong. | Add a replacement record holding the old odometer's final value and the new one's starting value. Distances are added across the change. |
| 3 | **Odometer values are stored twice**: on the fuel entry or expense, and again as an OdometerReading. Editing one could leave the other wrong, and sync makes that more likely. | Store only manual readings and replacements in OdometerReading. `VehicleCore` builds the full timeline from all sources. The user sees no difference. |
| 4 | **The full-tank method fails for most EV owners.** Many charge to 80% day to day, so they would see "One more full charge" for months. | For electric vehicles, label the switch "Charged to my usual level". The maths only needs two charges that end at the same level, so all rules and tests stay the same. |
| 5 | **Running cost with mixed currencies is undefined.** Amounts in different currencies must never be added. | Calculate it in the vehicle's own currency and state what was left out, for example "Excludes €84.00". |
| 6 | **SQLiteData brings 14 supporting packages** (listed in section 2). The brief says to ask before adding any package. | Approve them as part of SQLiteData. All are MIT or Apache 2.0. |

### Needed before milestone 2

| # | Problem | Recommendation |
| --- | --- | --- |
| 7 | **First run never asks for the fuel type**, but Add must know whether to say Fuel or Charge, and in which unit. | One row of fuel choices on the name and odometer page, with petrol preselected. A second fuel can be added in Vehicle detail. |
| 8 | **Two different vehicle lists.** Scope has car, motorcycle, scooter, van, truck and EV. The 3D section has seven body types. EV is a fuel, not a shape. | Use the seven body types everywhere (hatchback, sedan, SUV, pickup, van, motorcycle, scooter) and treat electric as a fuel type. Trucks use the pickup shape. |
| 9 | **Milestone 2 needs 2D vehicles**, but illustrations are on the list of things you supply. | I draw the seven side views in code. Paint, wheels, headlights and dust stay separate layers, so the later animations need no new art. You can replace them at any time. |

### Can wait

| # | Problem | Recommendation | Needed by |
| --- | --- | --- | --- |
| 10 | **The Siri example may not work in one breath.** Apple's guidance says shortcut phrases take values known ahead of time, not open-ended ones, so "Log 30 litres at 45,200" is unlikely to be possible as a single phrase. | "Log a fill-up in Odofill", then Siri asks for litres and odometer, then confirms. In Shortcuts, both can be filled in ahead. I will test the single phrase first. | Milestone 6 |
| 11 | **When Pro ends, extra vehicles become read-only**, but reminders are "never locked". | Read-only vehicles keep their existing reminders, Due items and export. Only adding and editing entries is paused. | Milestone 7 |
| 12 | **The ten-second goal has no fair automatic test**, because UI tests do not type like people. | Tests check that a repeat fill needs at most three fields and no scrolling. You time it on your phone. | Milestone 2 |

## 2. What I checked

Checked on 23 December 2026 against the installed SDK, Apple's documentation and the SQLiteData source.

| Item | Result |
| --- | --- |
| Tools on this Mac | Xcode 27.3, Swift 6.4.4, iOS 27.3 SDK. The system points at the Command Line Tools instead of Xcode, so project scripts set `DEVELOPER_DIR` and leave your setting alone. |
| Simulators | Only iOS 27.3 is installed. Testing the iOS 26 minimum needs the iOS 26 runtime, a download of several GB. |
| Oldest iPhone | iOS 26 and iOS 27 both run on iPhone 11, so the frame-rate target is realistic. |
| SQLiteData | Version 1.13.0, MIT, minimum iOS 16, sync needs iOS 17. A small test package built for iOS 26 in Swift 6 mode with no warnings. |
| Its supporting packages | GRDB, combine-schedulers, swift-clocks, swift-collections, swift-concurrency-extras, swift-custom-dump, swift-dependencies, swift-identified-collections, swift-issue-reporting, swift-perception, swift-sharing, swift-structured-queries. Also swift-syntax (build time) and swift-snapshot-testing (tests). |
| RealityKit `RealityView` | Available from iOS 18. SceneKit is officially deprecated, as the brief says. |
| VisionKit live scanner | Available from iOS 16. The app must check `isSupported` and offer typing instead. |
| Liquid Glass transparency | I found no API that reads the new slider. The app can read Reduce Transparency; both slider ends need checking by hand. |
| File export | `FileDocument` is marked for future deprecation in iOS 27. I will use the `Transferable` version of `fileExporter`. |
| Notification limit | Apple says only that the number is "limited by the system". Queuing the nearest 50 is a sensible margin. |
| One-month trial on a yearly plan | Allowed in App Store Connect. |
| Brief's numbers | I recalculated every mileage, cost and service-date case, and all match except the conflict in decision 1. All colour pairs pass 4.5:1; the lowest is 5.00. |

**Why SQLiteData and not SwiftData:** it gives direct control of the database, per-field conflict handling and testable sync. The cost is the extra packages and reliance on a small team. All database code stays inside `VehicleData`, so it can be replaced.

## 3. What sync requires from day one

Sync arrives in milestone 6, but these rules shape the first migration.

- **No renaming or removing** tables or columns after release. CloudKit does not allow deleting fields in production.
- **New columns** must be optional or have a default, so older app versions can still sync.
- **No unique constraints** except the primary key. Two phones could both mark March's cleaning as paid and create two payments. PaymentRecord therefore gets an ID derived from its recurring payment and period, so both copies become one.
- **No `Decimal` column type.** Decimals are stored as plain text such as `45.250`, never as floating point. Money stays an integer.
- **Photos and PDFs** go in their own table, which SQLiteData syncs as CloudKit assets. Images are resized before saving.
- **Conflicts:** the latest edit to each field wins. This cannot be customised, so two offline edits to the same field keep only the newer one. Separate entries are never lost.
- **Signing out of iCloud erases local data by default.** The app will override this and keep everything on the phone. If a different account signs in, it asks before mixing data.
- **Deleted rows** keep `deletedAt` for Undo and are removed for good after 30 days. Their photos go when the Undo time ends, to free iCloud space.

I suggest one change of order: a small two-device sync trial at the end of milestone 1, using a throwaway container. Finding a schema problem in milestone 6 would be expensive. It needs your Apple team ID.

## 4. File structure

```text
vehicle-app/
├── CLAUDE.md, PLAN.md, README.md
├── docs/
│   ├── SPEC.md                  the brief, word for word
│   └── reports/                 one short report per milestone, with screenshots
├── scripts/                     build, test and screenshot commands
├── VehicleApp.xcodeproj
├── App/                         thin shell: entry point, tabs, App Intents, assets
├── Widgets/                     widget and Control Center extension
├── UITests/
└── Packages/
    ├── VehicleCore/             Foundation only
    │   ├── Models/              Vehicle, EnergyEntry, Expense, Document…
    │   ├── Units/               distance, volume, energy, efficiency, Money
    │   ├── Odometer/            timeline, conflicts, replacements, prediction
    │   ├── Mileage/             segments, averages, cost per km
    │   ├── Schedule/            service due dates, recurring dates, reminders
    │   ├── Insights/            written findings for Stats
    │   └── Tests/
    ├── VehicleData/             SQLiteData lives here and nowhere else
    │   ├── Schema/              tables and numbered migrations
    │   ├── Repositories/        async protocols used by Features
    │   ├── Sync/                sync engine setup and account changes
    │   ├── Transfer/            CSV and JSON import and export
    │   └── Tests/
    ├── DesignSystem/            colours, type, motion tokens, haptics, 2D vehicles
    ├── Garage3D/                VehicleStage protocol, 2D fallback, RealityKit
    └── Features/                FirstRun, Garage, Add, Log, Stats, Due,
                                 VehicleDetail, Settings, Paywall, Debug
```

- Dependencies point one way: App → Features → VehicleData, DesignSystem and Garage3D → VehicleCore.
- `VehicleCore` models are plain Swift types. `VehicleData` maps them to its own table types, so no database code reaches the part meant for Android.
- Features use repository protocols, so previews and tests run without a database.
- Database reads and all calculations run off the main thread.
- Widgets read a small summary file written by the app instead of opening the database. This avoids iOS closing the app for holding a shared database lock.
- The Xcode project uses synchronised folders, so no project generator is needed.

## 5. Data model changes

The brief's entities stay, with these additions:

| Entity | Change |
| --- | --- |
| Every entity | `id`, `createdAt`, `updatedAt`, `deletedAt` |
| Every measured value | Entered value, entered unit and canonical value |
| Vehicle | Body type; first and optional second energy source |
| OdometerReading | Kind: manual or replacement, with old final and new starting values |
| Service items | Their own table, so one visit can complete several plans |
| ServicePlan | The user's starting "last done" only. Later values come from service records, so undoing a service corrects the due date |
| Attachment | Details in one table, file data in another. Documents use it too |

**Dates:** fuel entries and expenses store the exact time plus its time zone. Due dates, expiry dates and payment periods are calendar dates with no time, so travel and daylight saving cannot move them.

## 6. Calculations and tests

Tests come first. Every row of the brief's test table becomes a named test before the code exists. I will also test:

- editing, deleting or back-dating a middle entry; two entries on one day; two entries at the same odometer
- partial fills before the first full fill; a missed fill that is itself partial
- an odometer replaced in the middle of a segment
- L/100 km trends, where lower is better
- currencies with 0, 2 and 3 decimals, and comma or point as the decimal separator
- daylight-saving changes, 29 February, and a payment on the 31st over a full year
- vehicles with no entries, one entry, or no reading in the past 90 days

A prefilled price counts as the oldest edit. Typing litres calculates the total, typing the total calculates litres, and typing both recalculates the price.

Package tests run at the same time as each other. A generated set of 10 vehicles and 5,000 entries checks speed from milestone 1.

## 7. Milestones

I follow the brief's order. Each milestone ends with tests, light and dark screenshots, a commit, a short report and a stop for your review.

| Milestone | Notes | What I need from you |
| --- | --- | --- |
| 1. Foundation | **Built 23 December 2026**, see [the report](docs/reports/milestone-1.md). The sync trial is still open | Team ID for the trial |
| 2. First fill-up | Starts Garage3D with the 2D vehicles. The tank level is static until milestone 5 | Bundle ID to install on your iPhone; the iOS 26 simulator download |
| 3. Costs and due dates | Region-based document names: PUC, MOT, smog check | |
| 4. Stats | CSV for spreadsheets. JSON import as well as export, so a backup can be restored in full | Sample exports from fuel apps you want to support |
| 5. Motion | Simulators cannot measure real frame rates | An iPhone 11 and a ProMotion iPhone |
| 6. System features | Simulators do not receive sync pushes | Two devices on one iCloud account |
| 7. Pro | StoreKit's local testing covers most cases | Final prices; which widgets and icons are Pro |
| 8. Release | | App name, policy and support URLs, reviewed translations |
| 9. 3D garage | **Moved forward on 24 December 2026.** Models are built in Swift instead of a grey placeholder. Step 1, the hatchback, is ready for review: see [the report](docs/reports/milestone-9-step-1.md). Then the other six body types, then finishes, wheel styles and dust | A review of the look |
| 10. Petrol pumps | **Station maps moved from the Later column into the app on 25 December 2026.** Pumps and chargers nearby, and the pump of a fill-up, with Apple Maps only. The place ID is saved, no other map data. Live fuel prices stay in Later | Your review; the privacy answers for the App Store |
| 11. Loan | **Built on 25 December 2026**, at your request. Every vehicle can have a loan with a page of its own. An instalment never counts as spending or in the cost per km. Leases and balloon payments are not covered | Your review; a real statement to compare the estimate with |

## 8. Main risks

| Risk | What I will do |
| --- | --- |
| A schema mistake cannot be undone after release | Sync trial in milestone 1; a schema review with you before the first TestFlight build |
| SQLiteData changes or stops being maintained | Pin the version and keep it inside `VehicleData`; the JSON export is always complete |
| Fuel pour and wash effects are too slow on iPhone 11 | Measure each effect on the device as it is built, with a simpler version ready |
| Machine translation reads badly, especially in Hindi | A native speaker reviews each language before release |

## 9. To start milestone 1

1. Answers to decisions 1–6, or "go with the recommendations".
2. Permission to download the iOS 26 simulator runtime.
3. Your Apple team ID if you want the early sync trial. Everything else in milestone 1 can go ahead without it.
