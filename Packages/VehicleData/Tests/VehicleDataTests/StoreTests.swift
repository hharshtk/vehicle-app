import Foundation
import Synchronization
import Testing
import VehicleCore
@testable import VehicleData

func d(_ text: String) -> Decimal { Decimal(string: text)! }
let start = Date(timeIntervalSince1970: 1_767_225_600)  // 1 January 2026, 00:00 UTC

/// A clock the test moves by hand.
final class TestClock: Sendable {
  private let time = Mutex(start)
  var now: @Sendable () -> Date { { self.time.withLock { $0 } } }
  func advance(_ seconds: TimeInterval) { time.withLock { $0 += seconds } }
}

func moment(_ days: Double, zone: String = "Asia/Kolkata") -> Moment {
  Moment(date: start.addingTimeInterval(days * 86_400), timeZoneID: zone)
}

func car(currency: Currency = "INR") -> Vehicle {
  Vehicle(
    name: "Blue one", bodyType: .hatchback, make: "Any", model: "Car", year: 2021, registration: "KA 01 AB 1234",
    paintHex: "#1F4E8C", primaryEnergy: .petrol, secondaryEnergy: .cng, isHybrid: false,
    primaryCapacity: Quantity(37, .liters), secondaryCapacity: Quantity(d("8.5"), .kilograms),
    startingOdometer: Distance(d("6214"), .miles), startedAt: moment(0),
    expectedMonthlyDistance: .km(900), distanceUnit: .miles, volumeUnit: .ukGallons, currency: currency)
}

func fill(_ vehicle: Vehicle, day: Double = 1, odometer: Decimal = 6_500, liters: Decimal = 30, full: Bool = true) -> EnergyEntry {
  EnergyEntry(
    vehicleID: vehicle.id, moment: moment(day), odometer: Distance(odometer, .miles), source: .petrol,
    quantity: Quantity(liters, .liters), unitPrice: d("104.957"), total: Money(liters * d("104.957"), vehicle.currency),
    calculatedField: .total, isFull: full, station: "Highway", note: "Windy")
}

extension GarageStore {
  func vehicles() async throws -> [Vehicle] { try await contents().vehicles }
  func history(of id: UUID) async throws -> VehicleHistory? { try await contents().histories.first { $0.vehicle.id == id } }
  func attachments(of owner: UUID) async throws -> [VehicleCore.Attachment] { try await contents().attachments.filter { $0.ownerID == owner } }
}

@Suite("Store")
struct StoreTests {
  let clock = TestClock()

  func store() throws -> SQLiteGarageStore { try .inMemory(now: clock.now) }

  /// The model as it should come back: same content, stamped by the store.
  func saved<Record: VehicleRecord>(_ record: Record) -> Record {
    var record = record
    record.stamp = Stamp(createdAt: start, updatedAt: start)
    return record
  }

  @Test func everyRecordComesBackAsItWasTyped() async throws {
    let store = try store()
    let vehicle = car()
    let entry = fill(vehicle)
    let manual = OdometerReading(vehicleID: vehicle.id, moment: moment(2), kind: .manual(Distance(d("6600.5"), .miles)))
    let replaced = OdometerReading(
      vehicleID: vehicle.id, moment: moment(3), kind: .replacement(oldFinal: Distance(6_700, .miles), newStart: .km(5)))
    let expense = Expense(
      vehicleID: vehicle.id, moment: moment(4), category: .custom(UUID()), title: "Service", vendor: "Garage",
      amount: Money(d("4000.50"), "INR"), odometer: .km(120), warrantyEnds: CalendarDate("2027-02-28"), note: "Ok")
    let plan = ServicePlan(
      vehicleID: vehicle.id, item: .oil, everyDistance: .km(10_000), everyMonths: 12,
      startedOn: CalendarDate("2026-01-01")!, startedAt: Distance(6_214, .miles))
    let item = ServiceRecordItem(expenseID: expense.id, planID: plan.id, item: .custom, customName: "Wipers")
    let document = VehicleDocument(
      vehicleID: vehicle.id, type: .insurance, title: "Cover", provider: "Insurer", number: "P-123",
      startsOn: CalendarDate("2026-01-01"), expiresOn: CalendarDate("2026-12-31"),
      premium: Money(d("12.345"), "KWD"), reminderDays: [45, 3])
    let payment = RecurringPayment(
      vehicleID: vehicle.id, payee: "Cleaner", purpose: "Wash", category: .cleaning, amount: Money(600, "JPY"),
      rule: RecurrenceRule(frequency: .monthly, start: CalendarDate("2026-02-28")!, anchorDay: 31))
    let record = PaymentRecord(
      recurringPaymentID: payment.id, period: "2026-02", dueOn: CalendarDate("2026-02-28")!, amount: Money(600, "JPY"),
      paidOn: CalendarDate("2026-03-01"), status: .paid, expenseID: expense.id)
    let category = CustomCategory(name: "Car club", symbol: "flag.fill")
    let photo = Attachment(
      ownerType: .expense, ownerID: expense.id, fileName: "bill.heic", contentType: "public.heic", byteCount: 3)
    let file = AttachmentFile(file: Data([1, 2, 3]), thumbnail: Data([9]))

    try await store.save([vehicle, entry, manual, replaced, plan, expense, item, document, payment, record, category])
    try await store.save(photo, file: file)

    let contents = try await store.contents()
    let history = try #require(contents.histories.first)
    #expect(history.vehicle == saved(vehicle))
    #expect(history.energyEntries == [saved(entry)])
    #expect(history.readings == [saved(manual), saved(replaced)])
    #expect(history.expenses == [saved(expense)])
    #expect(history.serviceItems == [saved(item)])
    #expect(history.servicePlans == [saved(plan)])
    #expect(contents.documents == [saved(document)])
    #expect(contents.payments == [saved(payment)])
    #expect(contents.paymentRecords == [saved(record)])
    #expect(contents.categories == [saved(category)])
    #expect(contents.attachments == [saved(photo)])
    #expect(try await store.file(of: photo.id) == file)
  }

  @Test(arguments: ["0.1", "104.957", "1234567890.123456789", "0.000001", "-3.5"])
  func decimalsSurviveExactly(text: String) throws {
    #expect(try DecimalText.decode(DecimalText.encode(d(text)), "x") == d(text))
  }

  @Test func savingAgainUpdatesAndKeepsTheCreationTime() async throws {
    let store = try store()
    try await store.save([car()])
    var vehicle = try #require(try await store.vehicles().first)
    clock.advance(60)
    vehicle.name = "Renamed"
    try await store.save([vehicle])
    let vehicles = try await store.vehicles()
    #expect(vehicles.map(\.name) == ["Renamed"])
    #expect(vehicles.first?.stamp == Stamp(createdAt: start, updatedAt: start.addingTimeInterval(60)))
  }

  @Test func aFailedSaveChangesNothing() async throws {
    let store = try store()
    let vehicle = car()
    try await store.save([vehicle])
    let orphan = fill(car())  // Its vehicle was never saved.
    await #expect(throws: (any Error).self) { try await store.save([fill(vehicle), orphan]) }
    #expect(try await store.history(of: vehicle.id)?.energyEntries.isEmpty == true)
  }

  /// A paid period points to its expense. Callers must not have to know which one goes first.
  @Test func recordsSavedTogetherMayComeInAnyOrder() async throws {
    let store = try store()
    let vehicle = car()
    let payment = RecurringPayment(
      vehicleID: vehicle.id, payee: "Ravi", category: .cleaning, amount: Money(500, "INR"),
      rule: RecurrenceRule(frequency: .monthly, start: CalendarDate("2026-01-31")!, anchorDay: 31))
    let period = try #require(payment.nextOpenPeriod([]))
    let settled = payment.pay(period, at: moment(30))
    let expense = try #require(settled.expense)
    try await store.save([settled.record, expense, payment, vehicle])

    let contents = try await store.contents()
    #expect(contents.paymentRecords.map(\.expenseID) == [expense.id])
    #expect(contents.histories.first?.expenses.map(\.id) == [expense.id])
  }

  @Test func undoBringsBackTheEntryAndItsPhoto() async throws {
    let store = try store()
    let vehicle = car()
    let entry = fill(vehicle)
    let kept = Attachment(ownerType: .energyEntry, ownerID: entry.id, fileName: "a", contentType: "x", byteCount: 1)
    let removedEarlier = Attachment(ownerType: .energyEntry, ownerID: entry.id, fileName: "b", contentType: "x", byteCount: 1)
    try await store.save([vehicle, entry])
    try await store.save(kept, file: AttachmentFile(file: Data([1])))
    try await store.save(removedEarlier, file: AttachmentFile(file: Data([2])))
    try await store.delete([removedEarlier])
    clock.advance(10)

    try await store.delete([entry])
    #expect(try await store.history(of: vehicle.id)?.energyEntries.isEmpty == true)
    #expect(try await store.attachments(of: entry.id).isEmpty)

    clock.advance(4)
    try await store.purgeDeleted()  // Must not remove what Undo still needs.
    try await store.restore([entry])
    #expect(try await store.history(of: vehicle.id)?.energyEntries.map(\.id) == [entry.id])
    #expect(try await store.attachments(of: entry.id).map(\.fileName) == ["a"])
    #expect(try await store.file(of: kept.id) != nil)
  }

  @Test func oldDeletionsAreRemovedForGood() async throws {
    let store = try store()
    let (vehicle, other) = (car(), car())
    let (entry, otherEntry) = (fill(vehicle), fill(other))
    let photo = Attachment(ownerType: .energyEntry, ownerID: entry.id, fileName: "a", contentType: "x", byteCount: 1)
    let otherPhoto = Attachment(ownerType: .energyEntry, ownerID: otherEntry.id, fileName: "b", contentType: "x", byteCount: 1)
    try await store.save([vehicle, other, entry, otherEntry])
    try await store.save(photo, file: AttachmentFile(file: Data([1])))
    try await store.save(otherPhoto, file: AttachmentFile(file: Data([2])))
    try await store.delete([vehicle])

    clock.advance(29 * 86_400)
    try await store.purgeDeleted()
    #expect(try await count("vehicles", store) == 2)
    clock.advance(2 * 86_400)
    try await store.purgeDeleted()
    #expect(try await count("vehicles", store) == 1)
    #expect(try await count("energyEntries", store) == 1)
    #expect(try await count("attachments", store) == 1)
    #expect(try await count("attachmentFiles", store) == 1)
    #expect(try await store.file(of: otherPhoto.id) != nil)
  }

  @Test func dataIsStillThereAfterReopening() async throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID())/garage.sqlite")
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let vehicle = car()
    try await SQLiteGarageStore.open(at: url).save([vehicle, fill(vehicle)])
    let reopened = try SQLiteGarageStore.open(at: url)
    #expect(try await reopened.history(of: vehicle.id)?.energyEntries.count == 1)
  }

  /// Two vehicles share every table, so each must get back only its own records.
  @Test func eachVehicleGetsItsOwnRecords() async throws {
    let store = try store()
    let (first, second) = (car(), car())
    let (a, b) = (fill(first), fill(second))
    let service = Expense(vehicleID: second.id, moment: moment(3), category: .service, title: "Oil", amount: Money(10, "INR"))
    let job = ServiceRecordItem(expenseID: service.id, item: .oil)
    try await store.save([first, second, a, b, service, job])
    let histories = try await store.contents().histories
    #expect(histories.first { $0.vehicle.id == first.id }?.energyEntries.map(\.id) == [a.id])
    #expect(histories.first { $0.vehicle.id == first.id }?.serviceItems.isEmpty == true)
    #expect(histories.first { $0.vehicle.id == second.id }?.serviceItems.map(\.id) == [job.id])
  }

  @Test func whatBelongsToADeletedVehicleIsHiddenToo() async throws {
    let store = try store()
    let vehicle = car()
    let document = VehicleDocument(vehicleID: vehicle.id, type: .insurance)
    let payment = RecurringPayment(
      vehicleID: vehicle.id, payee: "Cleaner", category: .cleaning, amount: Money(1, "INR"),
      rule: RecurrenceRule(frequency: .monthly, start: CalendarDate("2026-01-31")!, anchorDay: 31))
    let paid = PaymentRecord(
      recurringPaymentID: payment.id, period: "2026-01", dueOn: CalendarDate("2026-01-31")!, amount: payment.amount)
    try await store.save([vehicle, document, payment, paid])
    try await store.delete([vehicle])
    let hidden = try await store.contents()
    #expect(hidden.documents.isEmpty && hidden.payments.isEmpty && hidden.paymentRecords.isEmpty)
    try await store.restore([vehicle])
    let back = try await store.contents()
    #expect(back.documents.count == 1 && back.payments.count == 1 && back.paymentRecords.count == 1)
  }

  @Test func deleteEverythingLeavesNoRow() async throws {
    let store = try store()
    let vehicle = car()
    let photo = Attachment(ownerType: .vehicle, ownerID: vehicle.id, fileName: "a", contentType: "x", byteCount: 1)
    let general = RecurringPayment(
      payee: "Parking", category: .parking, amount: Money(1, "INR"),
      rule: RecurrenceRule(frequency: .monthly, start: CalendarDate("2026-01-31")!, anchorDay: 31))
    try await store.save([vehicle, fill(vehicle), general, CustomCategory(name: "Club")])
    try await store.save(photo, file: AttachmentFile(file: Data([1])))
    try await store.deleteEverything()
    for table in ["vehicles", "energyEntries", "recurringPayments", "customCategories", "attachments", "attachmentFiles"] {
      #expect(try await count(table, store) == 0, "\(table)")
    }
  }

  @Test func twoPhonesMarkingOnePaymentMakeOneRecord() async throws {
    let store = try store()
    let payment = RecurringPayment(
      payee: "Cleaner", category: .cleaning, amount: Money(600, "INR"),
      rule: RecurrenceRule(frequency: .monthly, start: CalendarDate("2026-01-31")!, anchorDay: 31))
    func paid() -> PaymentRecord {
      PaymentRecord(
        recurringPaymentID: payment.id, period: "2026-02", dueOn: CalendarDate("2026-02-28")!, amount: payment.amount,
        status: .paid)
    }
    try await store.save([payment, paid()])
    try await store.save([paid()])
    #expect(try await store.contents().paymentRecords.count == 1)
  }

  @Test func fiveThousandEntriesLoadAndCalculateQuickly() async throws {
    let store = try store()
    var records: [any VehicleRecord] = []
    for _ in 0..<10 {
      let vehicle = car()
      records.append(vehicle)
      for index in 0..<500 {
        records.append(fill(vehicle, day: Double(index * 5), odometer: Decimal(6_300 + index * 250), full: index % 4 != 3))
      }
    }
    try await store.save(records)
    let clock = ContinuousClock()
    var histories: [VehicleHistory] = []
    let time = try await clock.measure {
      histories = try await store.contents().histories
      for history in histories { _ = VehicleAnalysis(history).runningCost() }
    }
    #expect(histories.reduce(0) { $0 + $1.energyEntries.count } == 5_000)
    // An unoptimised build. The app has one second for the whole launch.
    #expect(time < .seconds(2), "Took \(time)")
    print("5,000 entries loaded and calculated in \(time)")
  }
}
