# Vehicle app: iOS build prompt

## Mission and working rules

You are the lead iOS engineer and motion designer on Vehicle app an all-in-one vehicle app. It tracks fuel, mileage, distance, services, repairs, accessories, insurance and recurring payments such as a car cleaner, for any vehicle: car, motorcycle, scooter, van, truck or EV.

The product promise is **“Log a fill-up in ten seconds, and enjoy doing it.”** When a decision is unclear, choose what keeps that promise.

**How to work**

1. Read this whole prompt. Then write `PLAN.md` with your file structure, open questions and any part you think is wrong. Wait for approval before writing code.
2. Save the rules in this prompt to `CLAUDE.md` or `AGENTS.md` so later sessions follow them.
3. Build one milestone at a time, in the order given at the end. After each one, run the tests, take simulator screenshots in light and dark, commit, and stop for review.
4. Check every Apple API against current documentation before you use it. If an API named here is missing or has changed, say so and use the closest supported one. Never invent an API.
5. Write the calculation tests before the calculation code.
6. No placeholder features. A button that does nothing does not ship.
7. Add a third-party package only if it is listed under Stack. Ask before adding any other.

**Stop and ask the owner for:** app name, bundle ID, Apple team ID, final prices, 3D and illustration assets, translated text, and privacy policy and support URLs. Until then use the placeholders `[APP_NAME]` and `[BUNDLE_ID]`.

## Scope

Version 1 is an iPhone app that works fully offline and needs no account.

| Area | In version 1 | Later |
| --- | --- | --- |
| Vehicles | Many vehicles of any type; petrol, diesel, CNG, LPG, hybrid, electric | VIN or number-plate lookup |
| Fuel | Full and partial fills, charging sessions, price, station name, photo | Live fuel prices, station maps |
| Costs | Service, repair, accessories, insurance, tax, tolls, parking, fines, cleaning, custom categories | Bank or SMS import |
| Due dates | Service by date or distance, documents, recurring payments | Workshop booking |
| Stats | Mileage, running cost, spend by category, trends, monthly recap | Comparison with other owners |
| 3D garage | Generic 3D body types in the owner’s paint colour, built last | Exact makes and models, scan your own car |
| System | Widgets, Siri and Shortcuts, iCloud sync, CSV import and export | Apple Watch, CarPlay, OBD-II |
| Platform | iPhone | Android, then iPad layouts |

Do not build anything in the Later column. Do not design the code so that it blocks those features either.

## Stack and architecture

Build native: Swift and SwiftUI, in Xcode 27 with the iOS 27 SDK. Set the minimum deployment target to iOS 26.

| Need | Use | Note |
| --- | --- | --- |
| UI | SwiftUI | UIKit only where SwiftUI cannot do the job |
| Language | Swift 6 language mode, strict concurrency | No warnings in a release build |
| Storage and sync | SQLiteData (Point-Free, MIT) with its CloudKit sync | Check its current version and minimum iOS first. If it does not fit, propose SwiftData and explain the trade-off |
| Charts | Swift Charts | Custom drawing only for the hero gauge |
| 2D motion | SwiftUI animation, `Canvas`, SF Symbols effects, Metal shaders through SwiftUI | No Lottie |
| Character motion | Rive runtime, only if the owner supplies `.riv` files | Leave it out until then |
| 3D | RealityKit `RealityView` with USDZ files | Do not use SceneKit; Apple has deprecated it |
| Haptics | `sensoryFeedback`, Core Haptics for signature moments |  |
| Scanning | VisionKit and Vision text recognition, on device | Receipts and odometer |
| Payments | StoreKit 2 behind a `PurchaseService` protocol | No server needed for version 1 |
| System features | WidgetKit, App Intents, UserNotifications |  |
| Tests | Swift Testing for logic, XCUITest for key flows |  |

**Modules** (local Swift packages)

- `VehicleCore`: models, unit conversion, all calculations. Pure Swift and Foundation. It must not import SwiftUI, UIKit or any Apple UI framework, because it is the part most likely to be reused on Android.
- `VehicleData`: database, migrations, sync, import and export.
- `DesignSystem`: colours, type, components, motion tokens, haptics.
- `Garage3D`: everything RealityKit, behind a `VehicleStage` protocol with a 2D fallback.
- `Features`: one folder per screen.
- App target and widget extension: thin shells.

Views never calculate mileage or cost. They ask `VehicleCore`. Use `@Observable` view models and inject the clock, locale and calendar so tests can control them.

**Sync limit to respect:** iCloud does not reach Android. Give every record a UUID, `createdAt`, `updatedAt` and `deletedAt`, and keep a complete JSON export, so a cross-platform backend can be added later without losing data.

## Data model

Store what the user typed, plus a canonical value for maths. Someone who enters 6,214 miles must always see 6,214 miles, never 6,213.9.

| Entity | Key fields |
| --- | --- |
| Vehicle | name, type, make, model, year, registration, paint colour, energy sources (1 or 2), tank or battery capacity, starting odometer, expected monthly distance, units, currency, body model ID, archived |
| OdometerReading | vehicle, value, date, source (fuel, service, manual) |
| EnergyEntry | vehicle, date, odometer, source, quantity, unit price, total, currency, isFull, missedPrevious, station, note |
| Expense | vehicle, date, category, title, vendor, amount, currency, odometer, warranty end date, note |
| ServiceRecord | an Expense plus the service items completed |
| ServicePlan | vehicle, item (oil, tyres, brakes, chain, custom), every X distance, every Y months, last done |
| Document | vehicle, type, provider, number, start, expiry, premium, file, reminder days |
| RecurringPayment | vehicle (optional), payee, purpose, amount, frequency, anchor day, active |
| PaymentRecord | recurring payment, period, amount, paid date, status (due, paid, skipped) |
| Attachment | owner record, file, thumbnail |

**Rules**

- Money is integer minor units plus an ISO 4217 code. Support currencies with 0, 2 and 3 decimals (JPY, INR, KWD).
- Price per litre or gallon is a `Decimal` with at least 3 decimals.
- Distance is stored in kilometres and volume in litres as `Decimal`, next to the entered value and unit. CNG is in kilograms and electricity in kWh.
- Never add amounts in different currencies. Show one subtotal per currency.
- Odometer readings must rise with their dates. If one does not, explain the conflict and offer “Fix the reading” or “Odometer was replaced”.
- Deleting shows an Undo for 5 seconds. Deleting a vehicle asks for confirmation and suggests archiving first.
- Document numbers are masked on screen by default and never appear in notifications, widgets or logs.

## Calculation rules

Mileage uses the full-tank method. It is measured only between two full fills, so the app never guesses how much fuel was left in the tank.

1. **Segment.** From one full fill to the next. Distance = later odometer − earlier odometer. Fuel = every fill after the first full one, up to and including the second full one.
2. **Partial fills** add to the open segment and never produce a mileage figure themselves.
3. **Missed fill.** If an entry has `missedPrevious`, the segment that contains it has no mileage. If that entry is a full fill, a new segment starts there.
4. **Average mileage** = total distance ÷ total fuel over valid segments. Never average the individual mileage figures.
5. **Before the second full fill**, show “One more full tank to see your mileage”. Never show 0 or a made-up number.
6. **Two energy sources** (petrol plus CNG, plug-in hybrid): show energy cost per kilometre and total spend. Do not show mileage per fuel, because one odometer cannot separate them.
7. **Fuel cost per km** = cost of the fuel in valid segments ÷ distance in those segments. **Running cost per km** = all spending in a period ÷ distance in that period.
8. **Fill entry.** The user enters any two of quantity, unit price and total. Calculate the third and mark it as calculated. The last two fields edited win.
9. **Daily distance** = distance between the first and last odometer readings of the past 90 days ÷ days between them. It needs readings at least 14 days apart. Otherwise use the owner’s expected monthly distance ÷ 30.4.
10. **Service due** at the earlier of its date or its distance. Estimated odometer today = last reading + daily distance × days since. Label every predicted date “estimated”.
11. **Recurring dates** clamp to the end of short months and then return to the anchor day.

**Required test cases**

| Case | Input | Expected |
| --- | --- | --- |
| Two full fills | 10,000 km full; 10,450 km full, 30 L | 15.00 km/L; 6.67 L/100 km; 35.28 mpg US; 42.37 mpg UK |
| Partial fill between | then 10,700 km partial, 15 L; 10,950 km full, 20 L | 14.29 km/L for that segment |
| Average of both | 950 km, 65 L | 14.62 km/L (14.64 is the wrong method) |
| Missed fill | the 10,950 km entry has `missedPrevious` | no mileage for that segment; average stays 15.00 km/L |
| UK units | 300 miles, 34.1 L | 39.99 mpg UK |
| US units | 320 miles, 10 US gal | 32.0 mpg US |
| Electric | 300 km, 48 kWh | 6.25 km/kWh; 160 Wh/km; 3.88 mi/kWh |
| Fuel cost | 950 km, fuel at 100 per litre | 6.84 per km |
| Running cost | same, plus a 4,000 service | 11.05 per km |
| Service prediction | 20,000 km on 1 Oct 2026; 21,800 km on 30 Nov; today 10 Dec; due at 23,000 km or 1 Mar 2027 | 30 km a day; 22,100 km today; due about 9 Jan 2027 |
| Payment day 31 | 2027 | 31 Jan, 28 Feb, 31 Mar, 30 Apr |

Also test: deleting or back-dating a middle entry recalculates everything after it; daylight-saving changes; a leap year; and a vehicle with no entries.

## Screens and flows

Four tabs: **Garage, Log, Stats, Due**. One Add button is reachable from every tab. Settings opens from Garage.

**1. First run (under one minute)**

- Pick a vehicle type, then a paint colour. The vehicle on screen changes as they choose.
- Enter a name and the current odometer reading. Make, model and year are optional.
- Units and currency come from the phone’s region, shown on one line with a Change button.
- No sign-up, no paywall and no permission request here.

**2. Garage**

- The vehicle fills the top half. Swipe sideways to change vehicle.
- Below it: the odometer, current mileage with its change from the average, spend this month, and the next thing due.
- The three most recent entries.
- Empty state: the chosen vehicle with a dry fuel gauge and one button, “Add first fill-up”.

**3. Add**

- A sheet with five choices: Fuel or Charge, Service, Expense, Payment, Odometer. It opens on Fuel.
- **Fuel:** odometer, any two of quantity, price and total, and a Full tank switch that is on by default. Pre-fill the last price, fuel type and station.
- Show the last odometer reading next to the field, and the distance since then as the user types.
- Date, station, photo, note and “I missed a fill-up” sit under More.
- Target: ten seconds and at most three fields for a repeat fill.

**4. Log**

- One timeline of everything, grouped by month with a month total. Filter by category and vehicle. Search by vendor or note.
- Swipe to edit or delete. Tap for detail with its photo or receipt.

**5. Stats**

- Period picker: month, 3 months, year, all time.
- Mileage trend with the average line, and best and worst tanks marked.
- Spend by category, running cost per km or mile, fuel price paid over time, distance per month.
- Each chart has a one-sentence finding above it, such as “Your last tank went 6% further than usual.” Generate it from rules, not from AI.
- Fewer than 3 data points: say what is needed instead of drawing an empty chart.

**6. Due**

- One list sorted by urgency: overdue, next 7 days, next 30 days, later.
- Holds services, documents and recurring payments. Each row has one clear action: Done, Renewed or Paid.
- **Car cleaner:** payee, monthly amount, due day. Marking it paid creates the expense and the next due date. The user can edit that month’s amount or skip it.
- **Documents:** insurance, registration, licence, road tax, inspection. Suggest names by region: PUC in India, MOT in the UK, smog check in the US.

**7. Vehicle detail**

- Specifications, service plan, documents, 3D view, total cost of ownership and a PDF history report for resale.

**8. Settings**

- Units, currency, reminders, sound and haptics, app icon, iCloud status, import, export, subscription, privacy, delete all data.

Every screen needs a loading, empty, error and long-text state. Import CSV with a column-mapping step, so people can move from other fuel apps.

## Design system

The idea: **your vehicle is the interface.** Its paint colour becomes the app’s accent, and its condition shows what needs attention. A car due for a clean looks dusty. A car low on data has a dry gauge. Everything around it stays quiet.

**Principles**

1. One hero per screen. The vehicle or one number, never both at full size.
2. Numbers first. Labels are small and plain.
3. Playful in moments, calm in use. Delight comes after a task is finished. During typing, only the fuel level responds.
4. Look like an iPhone app. Use system navigation, sheets, menus and Liquid Glass bars. Do not put glass on content cards.
5. No gradients as decoration, no neon speed lines, no fake carbon fibre.

**Colour** (all text pairs below pass 4.5:1 on both background and card)

| Role | Light | Dark |
| --- | --- | --- |
| Background | #EEF0F2 | #0E1116 |
| Card | #FFFFFF | #1A1F27 |
| Text | #14181F | #F2F4F7 |
| Secondary text | #55606E | #A3AEBD |
| Fuel and energy | #A84B08 | #FBBF24 |
| Service and repair | #1D4ED8 | #7AA2FF |
| Insurance and documents | #6D28D9 | #B79CFF |
| Cleaning | #0F6E68 | #4FD1C5 |
| Accessories | #BE185D | #FF8FB8 |
| Overdue | #B91C1C | #FF8A80 |

- The accent is the paint colour, adjusted in lightness until it reaches 4.5:1 against the card. White, black and silver vehicles use the main text colour as accent.
- Never use colour alone. Every category also has an SF Symbol and a label.

**Type**

- System font only. Large numbers use the expanded width, semibold, with monospaced digits. Everything else uses the standard width.
- Use Dynamic Type styles, never fixed sizes. Test up to the largest accessibility size.

**Layout**

- Spacing steps: 4, 8, 12, 16, 24, 32. Card corner radius 20, controls 12.
- Main actions sit in the lower half of the screen. Touch targets are at least 44 × 44 points.
- Layouts adapt to any window size. Do not hard-code screen widths.

**Words**

- Short and friendly, with real numbers: “Insurance ends in 12 days”, not “Action required”.
- Button names match their results: Save fill-up, then “Fill-up saved”.
- No guilt and no fake urgency.

**Sound and haptics**

- Sound is off by default and follows the silent switch. Haptics are on and can be turned off.

## Motion

Spend the animation budget on a few memorable moments. Keep repeated actions fast.

**Motion tokens** (define once in `DesignSystem`, use everywhere)

| Token | Value | For |
| --- | --- | --- |
| `tap` | snappy, 0.20 s | Buttons, toggles, selection |
| `move` | smooth, 0.35 s | Sheets, layout changes, navigation |
| `play` | bouncy, 0.50 s, small bounce | Rewards only |
| `count` | ease-out, 0.60 s | Numbers and gauges |

**Signature moments**

| Moment | What happens | Length | Reduce Motion version |
| --- | --- | --- | --- |
| Fuel pour | In the Add sheet, liquid rises inside a tank shape as the quantity is typed. The surface ripples and tilts slightly with the phone | Live | Level changes with a fade, no ripple |
| Fill-up saved | The nozzle clicks off with one firm haptic, the sheet closes, and the odometer digits roll to the new value | 0.9 s | Digits cross-fade, haptic stays |
| Mileage reveal | After a full tank the vehicle drives along a road line whose length is the distance covered. The mileage counts up at the end. A personal best flashes the headlights | 1.6 s | Result appears at once with a “Personal best” label |
| Garage swipe | Vehicles roll in and out and the wheels turn by the distance dragged. The accent colour blends between vehicles | Follows finger | Plain page change |
| Wash | Dust builds on the vehicle as a cleaning payment comes due. Marking it paid wipes the vehicle clean behind a squeegee, with soft ticks | 1.2 s | Dust fades out |
| Service done | A bolt tightens a quarter turn and the service ring refills | 0.7 s | Ring changes with a fade |
| Monthly recap | Five full-screen cards: distance, spend, best tank, biggest cost, next up. The last one can be shared | User paced | Fades only |

**Rules**

- Every animation can be interrupted. Input is never blocked, and a tap skips to the end.
- The full mileage reveal plays once per tank. Reopening the entry shows the result.
- Animate position, scale, opacity and shader values. Do not animate blur or layout on large lists.
- When the app is in the background, a sheet covers the view, or Low Power Mode is on, stop continuous drawing.
- Target 120 fps on ProMotion iPhones and a steady 60 fps on iPhone 11. Measure with Instruments, not by eye.
- Build a hidden Motion Lab screen in debug builds that plays every moment, with sliders for its values. The owner will use it to tune the feel.
- No animation carries information that is not also in text.

## 3D garage

Build this last. The app must be complete and enjoyable with 2D vehicle illustrations, so a 3D delay never blocks the launch.

**Version 1 behaviour**

- Generic, unbranded body types: hatchback, sedan, SUV, pickup, van, motorcycle, scooter. They match a real category, not a real model.
- Drag to orbit, pinch to zoom, double tap to reset. The camera cannot go under the floor or inside the body.
- Paint colour, finish (solid, metallic, matte) and wheel style can be changed.
- Dust and clean states use the same value as the Wash animation.
- A soft studio light with a contact shadow. No heavy scenery.

**Asset contract** (give this to the 3D artist)

| Item | Requirement |
| --- | --- |
| Format | USDZ, metres, Y up, origin on the ground at the centre |
| Size | At most 60,000 triangles and 8 MB per vehicle |
| Named parts | `Body`, `Glass`, `Wheel_FL`, `Wheel_FR`, `Wheel_RL`, `Wheel_RR`, `Headlights`, `Taillights`; `Wheel_F` and `Wheel_R` for two-wheelers |
| Pivots | Each wheel rotates around its own axle |
| Materials | Paint is a separate material that can be recoloured |
| Rights | Original or licensed for commercial app use, with no maker logos, badges or trademarked names |

**Engineering rules**

- Load models asynchronously and show the 2D illustration until ready. Keep one model in memory at a time.
- Render only while something moves. Turn off reflections and lower resolution when the phone is hot or in Low Power Mode.
- If a model fails to load, stay on the 2D illustration without an error message.
- Until real assets arrive, build with a simple grey placeholder made from basic shapes. Do not download car models from the internet.

## Reminders, widgets and Siri

**Reminders**

- Use local notifications. Ask for permission only when the user first turns on a reminder, and explain why.
- Defaults: documents 30, 7 and 1 days before; services 14 and 3 days before the estimated date; payments on the day at 9:00 local time.
- Notification actions: Mark as paid, Mark as done, Remind me tomorrow.
- iOS limits how many local notifications an app can queue. Schedule the nearest 50 and refill the queue at each launch, after each edit and in background refresh.
- Recalculate distance-based reminders after every odometer change.
- If permission is denied, the Due tab still shows everything. Nothing else breaks.

**Widgets**

- Small: next thing due. Medium: mileage, month spend and an Add button. Lock Screen: days or distance to next service.
- A Control Center button that opens Add fuel.
- Hide amounts when the phone is locked if the user chooses.

**Siri and Shortcuts** (App Intents)

- Log a fill-up, update odometer, get mileage, what is due next, how much did I spend this month.
- “Log 30 litres at 45,200” confirms the details before saving.

## Free and paid plans

The free app must be good enough to recommend. Logging, reminders and export are never locked, because losing those makes people leave. There are no ads.

| Feature | Free | Pro |
| --- | --- | --- |
| Vehicles | 2 active | Unlimited |
| Fuel, expense, service and payment entries | Unlimited | Unlimited |
| Mileage, running cost, core charts | Yes | Yes |
| Reminders and Due list | Yes | Yes |
| iCloud sync, CSV and JSON export | Yes | Yes |
| Photos and documents | 10 files | Unlimited |
| Receipt and odometer scanning | 5 tries | Unlimited |
| 3D garage | Your body type in your paint colour | All finishes and wheel styles |
| Advanced stats, year comparison, cost forecast |  | Yes |
| PDF history report for resale |  | Yes |
| Extra widgets and app icons |  | Yes |

**Products** (starting prices for the owner to confirm)

| Product | US | India |
| --- | --- | --- |
| Pro monthly | $2.99 | ₹99 |
| Pro yearly, with a one-month free trial | $14.99 | ₹599 |
| Pro lifetime, one payment | $34.99 | ₹1,499 |

Set the other regions by local price level in App Store Connect, not by exchange rate. Always display StoreKit’s own localised price. Never hard-code one.

**Paywall rules**

- Show it only when someone taps a Pro feature, or once after their second mileage result. Never on first launch.
- State the price, billing period, trial length and what happens when the trial ends, in readable type. Close is visible at once.
- Include Restore purchases, Manage subscription, Terms and Privacy.
- Handle renewals, refunds, grace period, Family Sharing, pending purchases and offline use.
- When Pro ends, keep all data readable and exportable. Extra vehicles become read-only; the user picks which two stay active. Delete nothing.

## International, privacy, accessibility and App Store

**International**

- Units are set per vehicle: km or miles; litres, US gallons or UK gallons; and km/L, L/100 km, mpg US or mpg UK. The UK default is miles, litres bought and mpg UK.
- L/100 km is better when lower. Trends, arrows and “best tank” must respect that.
- Format all numbers, dates and money with the system formatters. Accept both comma and point as the decimal separator.
- Put all text in String Catalogs with plural rules and translator comments. Launch languages: English, Hindi, Spanish, German, Brazilian Portuguese.
- Leave room for text 40% longer than English. Test right-to-left layout now, even though Arabic comes later.
- Do not assume fuel names. “Petrol” is “gas” in the US and “gasolina” in Spanish.

**Privacy**

- Data stays on the phone and in the user’s own iCloud. No account, no ads, no third-party analytics or tracking in version 1.
- Scan receipts on the device. If a later version sends anything to an outside AI service, ask first and name the service.
- Offer Face ID lock for documents. Ask for camera and photo access only at the moment of use.
- Provide a working Delete all data that also clears iCloud.

**Accessibility**

- Every flow works with VoiceOver, Dynamic Type at the largest size, Reduce Motion, Increase Contrast and Reduce Transparency.
- Charts have audio graphs and a text summary. The 3D view has a spoken description and buttons to rotate it.
- Test bars and custom controls at both ends of the iOS 27 Liquid Glass transparency setting.

**App Store**

- Digital features use in-app purchase only. Restore must work.
- The privacy policy link is in the app and in App Store Connect.
- Do not use maker names, logos or real car shapes in the icon, screenshots or bundled content. A user may type their own make and model.
- Never require notifications, camera or location to use the app.

## Milestones

Each milestone ends with a build the owner can use on a real iPhone.

1. **Foundation.** Modules, design tokens, database with migrations, and `VehicleCore` with every required test passing. *Done when:* all test cases above are green and a debug screen shows the tokens in light and dark.
2. **First fill-up.** First run, Garage, Add fuel, Log. 2D vehicles and plain transitions. *Done when:* a repeat fill takes ten seconds or less, and restarting the app loses nothing.
3. **All costs and due dates.** Service, expenses, documents, recurring payments, Due tab and reminders. *Done when:* a car-cleaner payment set for the 31st behaves correctly for a full year in tests.
4. **Stats.** Charts, written findings, running cost, CSV import and export. *Done when:* exporting and importing into a fresh install gives identical totals.
5. **Motion.** The seven signature moments, haptics and Motion Lab. *Done when:* each one has its Reduce Motion version and meets the frame-rate target on the oldest supported iPhone.
6. **System features.** iCloud sync, widgets, App Intents, receipt and odometer scanning. *Done when:* two devices edited offline agree after both reconnect, with no lost entry.
7. **Pro.** StoreKit 2, paywall and feature limits. *Done when:* buy, restore, trial end, refund and expiry all pass in StoreKit testing.
8. **Polish and release.** Translations, accessibility pass, performance, App Store screenshots and privacy label. *Done when:* the release checklist is complete and a TestFlight build is live.
9. **3D garage.** Joins the first release if assets are ready. Otherwise it is the first update.

**Quality bar for every milestone**

- Launch to a usable screen in under 1 second on a recent iPhone, with 10 vehicles and 5,000 entries loaded.
- No crashes, no compiler warnings and no main-thread database work.
- A short report: what was built, what was tested, what was not, and anything that differs from this prompt.
