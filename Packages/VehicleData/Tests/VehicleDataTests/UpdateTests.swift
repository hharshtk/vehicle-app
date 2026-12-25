import Foundation
import Testing
import VehicleCore
@testable import VehicleData

/// The owner's iPhone holds a database written by an earlier version of the app. Each new version must open it and
/// keep every record, so the files `garage-v1.sqlite` to `garage-v3.sqlite` are never written again.
///
/// When a new migration goes onto a phone, add records that use it and write the next file:
/// `WRITE_GARAGE=<path>/garage-v4.sqlite swift test --filter UpdateTests`
/// Then merge its write-ahead log, so the one file is complete: `sqlite3 garage-v4.sqlite "pragma wal_checkpoint(TRUNCATE)"`.
@Suite("Updating the app")
struct UpdateTests {
  @Test func aDatabaseFromTheFirstVersionKeepsEverything() async throws {
    try await opens("garage-v1", with: Self.records)
  }

  /// Version 2 links a fill-up to its pump in Apple Maps.
  @Test func aDatabaseFromTheSecondVersionKeepsEverything() async throws {
    try await opens("garage-v2", with: Self.records + [Self.linkedFill])
  }

  /// Version 3 has loans.
  @Test func aDatabaseFromTheThirdVersionKeepsEverything() async throws {
    try await opens("garage-v3", with: Self.records + [Self.linkedFill] + Self.loan)
  }

  @Test func anOldGarageCanGetALoan() async throws {
    let (store, folder) = try copy(of: "garage-v2")
    defer { try? FileManager.default.removeItem(at: folder) }
    try await store.save(Self.loan)
    let contents = try await store.contents()
    #expect(contents.loans.count == 1)
    #expect(contents.loanEntries.count == 2)
  }

  @Test func anOldFillGetsALinkWithoutLosingAnything() async throws {
    let (store, folder) = try copy(of: "garage-v1")
    defer { try? FileManager.default.removeItem(at: folder) }
    let old = try #require(try await store.history(of: Self.id(1))?.energyEntries.first)
    #expect(old.stationPlaceID == nil)
    var linked = old
    linked.stationPlaceID = "I63802885C8189B2B"
    try await store.save([linked])
    let new = try #require(try await store.history(of: Self.id(1))?.energyEntries.first)
    linked.stamp.updatedAt = new.stamp.updatedAt
    #expect(new == linked)
  }

  private func copy(of name: String) throws -> (store: SQLiteGarageStore, folder: URL) {
    let written = try #require(Bundle.module.url(forResource: name, withExtension: "sqlite", subdirectory: "Fixtures"))
    let folder = FileManager.default.temporaryDirectory.appending(path: "\(UUID())")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let copy = folder.appending(path: "garage.sqlite")
    try FileManager.default.copyItem(at: written, to: copy)
    return (try SQLiteGarageStore.open(at: copy), folder)
  }

  private func opens(_ name: String, with records: [any VehicleRecord]) async throws {
    let (store, folder) = try copy(of: name)
    defer { try? FileManager.default.removeItem(at: folder) }

    let expected = try SQLiteGarageStore.inMemory(now: { start })
    try await expected.save(records)
    let (old, new) = (try await store.contents(), try await expected.contents())
    #expect(old.histories.count == 2)
    #expect(old.histories == new.histories)
    #expect(old.documents == new.documents)
    #expect(old.payments == new.payments)
    #expect(old.paymentRecords == new.paymentRecords)
    #expect(old.loans == new.loans)
    #expect(old.loanEntries == new.loanEntries)
    #expect(old.categories == new.categories)
    #expect(old.attachments == new.attachments)
    let file = try await store.file(of: Self.id(12))
    #expect(file == Self.photo)

    // It is still a garage you can add to.
    var next = Self.fill
    next.id = UUID()
    next.moment = moment(20)
    try await store.save([next])
    let entries = try await store.history(of: Self.id(1))?.energyEntries
    #expect(entries?.count == records.count { $0 is EnergyEntry } + 1)
  }

  @Test(.enabled(if: ProcessInfo.processInfo.environment["WRITE_GARAGE"] != nil))
  func writeTheFileForANewVersion() async throws {
    let path = try #require(ProcessInfo.processInfo.environment["WRITE_GARAGE"])
    try #require(!FileManager.default.fileExists(atPath: path))
    let store = try SQLiteGarageStore.open(at: URL(filePath: path), now: { start })
    try await store.save(Self.records + [Self.linkedFill] + Self.loan, files: [Self.id(12): Self.photo])
  }

  // MARK: What is in the file: every kind of record, with no field left empty

  private static func id(_ number: Int) -> UUID { UUID(uuidString: "00000000-0000-4000-8000-0000000000\(number + 10)")! }

  private static let photo = AttachmentFile(file: Data([1, 2, 3]), thumbnail: Data([9]))

  private static let fill = EnergyEntry(
    id: id(3), vehicleID: id(1), moment: moment(9.437), odometer: Distance(d("6801.4"), .miles), source: .cng,
    quantity: Quantity(d("8.123456789"), .kilograms), unitPrice: d("79.505"), total: Money(d("645.85"), "INR"),
    calculatedField: .unitPrice, isFull: false, missedPrevious: true, station: "Highway", note: "Windy")

  /// Not in `records`, because the file of version 1 cannot have it.
  private static let linkedFill: EnergyEntry = {
    var fill = Self.fill
    fill.id = id(14)
    fill.moment = moment(10.25)
    fill.odometer = Distance(6_850, .miles)
    fill.stationPlaceID = "I63802885C8189B2B"
    return fill
  }()

  private static let loan: [any VehicleRecord] = [
    Loan(
      id: id(15), vehicleID: id(1), lender: "Bank", principal: Money(800_000, "INR"), instalment: Money(d("16606.68"), "INR"), months: 60,
      rate: d("9.000001"), calculatedField: .rate, firstDue: CalendarDate("2026-02-28")!, anchorDay: 31, isAutomatic: true,
      trackedFrom: CalendarDate("2026-03-01")!, closingSteps: [.letter], note: "Two keys"),
    LoanEntry(loanID: id(15), kind: .instalment, on: CalendarDate("2026-03-30")!, amount: Money(d("16606.68"), "INR"), period: "2026-03"),
    LoanEntry(
      id: id(16), loanID: id(15), kind: .extra, on: CalendarDate("2026-04-02")!, amount: Money(5_000, "INR"), fee: Money(d("59.5"), "INR"),
      effect: .lower),
  ]

  private static let records: [any VehicleRecord] = [
    Vehicle(
      id: id(1), name: "Blue one", bodyType: .hatchback, make: "Any", model: "Car", year: 2021, registration: "KA 01 AB 1234",
      paintHex: "#1F4E8C", primaryEnergy: .petrol, secondaryEnergy: .cng, isHybrid: true, primaryCapacity: Quantity(37, .liters),
      secondaryCapacity: Quantity(d("8.5"), .kilograms), startingOdometer: Distance(d("6214.5"), .miles), startedAt: moment(0),
      expectedMonthlyDistance: .km(900), distanceUnit: .miles, volumeUnit: .ukGallons, economyUnit: .litersPer100Km,
      currency: "INR", bodyModelID: "later"),
    Vehicle(
      id: id(2), name: "Old bike", bodyType: .scooter, paintHex: "#B3261E", primaryEnergy: .electric, startingOdometer: .km(0),
      startedAt: moment(0), currency: "KWD", archivedAt: start.addingTimeInterval(0.123)),
    fill,
    OdometerReading(id: id(4), vehicleID: id(1), moment: moment(2), kind: .manual(Distance(d("6600.5"), .miles))),
    OdometerReading(
      id: id(5), vehicleID: id(1), moment: moment(12), kind: .replacement(oldFinal: Distance(6_900, .miles), newStart: .km(5))),
    CustomCategory(id: id(6), name: "Loan \"home\", 5%\nnew line", symbol: "banknote"),
    ServicePlan(
      id: id(7), vehicleID: id(1), item: .custom, customName: "Chain", everyDistance: .km(10_000), everyMonths: 12,
      startedOn: CalendarDate("2026-01-01")!, startedAt: Distance(6_214, .miles)),
    Expense(
      id: id(8), vehicleID: id(1), moment: moment(4), category: .service, title: "Service", vendor: "Garage",
      amount: Money(d("4000.50"), "INR"), odometer: .km(10_700), warrantyEnds: CalendarDate("2027-02-28"), note: "Ok"),
    Expense(id: id(9), vehicleID: id(1), moment: moment(5), category: .custom(id(6)), title: "", amount: Money(d("1.234"), "KWD")),
    ServiceRecordItem(id: id(10), expenseID: id(8), planID: id(7), item: .custom, customName: "Wipers"),
    VehicleDocument(
      id: id(11), vehicleID: id(1), type: .insurance, title: "Cover", provider: "Insurer", number: "P-123",
      startsOn: CalendarDate("2026-01-01"), expiresOn: CalendarDate("2026-12-31"), premium: Money(d("12.345"), "KWD"),
      reminderDays: [45, 3], note: "Paper copy in the car"),
    VehicleCore.Attachment(
      id: id(12), ownerType: .document, ownerID: id(11), fileName: "cover.heic", contentType: "public.heic", byteCount: 3),
    RecurringPayment(
      id: id(13), vehicleID: id(1), payee: "Cleaner", purpose: "Wash", category: .cleaning, amount: Money(600, "JPY"),
      rule: RecurrenceRule(frequency: .monthly, start: CalendarDate("2026-02-28")!, anchorDay: 31), isActive: false),
    PaymentRecord(
      recurringPaymentID: id(13), period: "2026-02", dueOn: CalendarDate("2026-02-28")!, amount: Money(600, "JPY"),
      paidOn: CalendarDate("2026-03-01"), status: .paid, expenseID: id(9)),
  ]
}
