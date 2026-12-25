import Foundation
import Testing
import VehicleCore
@testable import VehicleData

@Suite("Backup")
struct BackupTests {
  private let clock = TestClock()
  private let photo = AttachmentFile(file: Data((0..<2_000).map { UInt8($0 % 251) }), thumbnail: Data([1, 2, 3]))

  private func store() throws -> SQLiteGarageStore { try .inMemory(now: clock.now) }

  /// One record of every kind, with values that are easy to get wrong.
  private func everything() -> (records: [any VehicleRecord], photo: VehicleCore.Attachment) {
    let vehicle = car()
    var archived = car(currency: "KWD")
    archived.archivedAt = start.addingTimeInterval(0.123)
    let first = fill(vehicle, day: 1, odometer: 6_500)
    var second = fill(vehicle, day: 9.437, odometer: d("6801.4"), liters: d("28.123456789"))
    second.stationPlaceID = "I63802885C8189B2B"
    let category = CustomCategory(name: "Loan \"home\", 5%\nnew line", symbol: "banknote")
    let service = Expense(
      vehicleID: vehicle.id, moment: moment(4), category: .service, title: "Service", amount: Money(d("4000.50"), "INR"), odometer: .km(10_700))
    let loan = Expense(vehicleID: vehicle.id, moment: moment(5), category: .custom(category.id), title: "", amount: Money(d("1.234"), "KWD"))
    let plan = ServicePlan(
      vehicleID: vehicle.id, item: .oil, everyDistance: .km(10_000), startedOn: CalendarDate("2026-01-01")!, startedAt: Distance(6_214, .miles))
    let payment = RecurringPayment(
      vehicleID: vehicle.id, payee: "Ravi", category: .cleaning, amount: Money(500, "INR"),
      rule: RecurrenceRule(frequency: .monthly, start: CalendarDate("2026-01-31")!, anchorDay: 31))
    let period = payment.nextOpenPeriod([])!
    let borrowed = Loan(
      vehicleID: vehicle.id, lender: "Bank \"one\"", principal: Money(800_000, "INR"), instalment: Money(d("16606.68"), "INR"), months: 60,
      rate: d("9.000001"), calculatedField: .rate, firstDue: CalendarDate("2026-02-28")!, anchorDay: 31, isAutomatic: false,
      trackedFrom: CalendarDate("2026-03-01")!, closingSteps: [.letter, .insurer], note: "Two keys")
    let paid = payment.pay(period, at: moment(30))
    let document = VehicleDocument(vehicleID: vehicle.id, type: .insurance, number: "PN-1", expiresOn: CalendarDate("2027-01-05"), reminderDays: [60, 1])
    let picture = Attachment(ownerType: .document, ownerID: document.id, fileName: "a.jpg", contentType: "image/jpeg", byteCount: 2_000)
    return (
      [
        vehicle, archived, first, second, category, service, loan, plan,
        ServiceRecordItem(expenseID: service.id, planID: plan.id, item: .custom, customName: "Wipers"),
        OdometerReading(vehicleID: vehicle.id, moment: moment(2), kind: .manual(Distance(d("6600.5"), .miles))),
        OdometerReading(vehicleID: vehicle.id, moment: moment(12), kind: .replacement(oldFinal: Distance(6_900, .miles), newStart: .km(5))),
        payment, paid.record, paid.expense!, document, borrowed,
        LoanEntry(loanID: borrowed.id, kind: .instalment, on: CalendarDate("2026-03-31")!, amount: borrowed.instalment, period: "2026-03"),
        LoanEntry(loanID: borrowed.id, kind: .extra, on: CalendarDate("2026-04-02")!, amount: Money(5_000, "INR"), fee: Money(d("59.5"), "INR"), effect: .lower),
      ], picture
    )
  }

  private func filled() async throws -> SQLiteGarageStore {
    let store = try store()
    let (records, picture) = everything()
    try await store.save(records)
    try await store.save(picture, file: photo)
    return store
  }

  private func backup(of store: SQLiteGarageStore) async throws -> Data {
    let url = FileManager.default.temporaryDirectory.appending(path: "backup-\(UUID()).json")
    defer { try? FileManager.default.removeItem(at: url) }
    try await store.writeBackup(to: url)
    return try Data(contentsOf: url)
  }

  @Test func aFreshInstallGetsEverythingBack() async throws {
    let old = try await filled()
    let backup = try GarageBackup(await backup(of: old))
    let new = try store()
    try await new.restore(backup)

    let before = try await old.contents()
    let after = try await new.contents()
    #expect(before.histories.count == 2)
    #expect(after.histories == before.histories)
    #expect(after.documents == before.documents)
    #expect(after.payments == before.payments)
    #expect(after.paymentRecords == before.paymentRecords)
    #expect(before.loans.count == 1)
    #expect(after.loans == before.loans)
    #expect(before.loanEntries.count == 2)
    #expect(after.loanEntries == before.loanEntries)
    #expect(after.categories == before.categories)
    #expect(after.attachments == before.attachments)
    let picture = try #require(after.attachments.first)
    let file = try await new.file(of: picture.id)
    #expect(file == photo)
  }

  /// Older versions of the app read version 1 and would silently leave loans out, so only a garage with a loan needs a newer one.
  @Test func aGarageWithoutLoansStillWritesTheFirstVersion() async throws {
    let store = try store()
    try await store.save([car()])
    let without = String(decoding: try await backup(of: store), as: UTF8.self)
    #expect(without.contains(#""version":1"#))
    #expect(!without.contains("loan"))
    #expect(throws: Never.self) { try GarageBackup(Data(without.utf8)) }
    let with = String(decoding: try await backup(of: try await filled()), as: UTF8.self)
    #expect(with.contains(#""version":2"#))
  }

  @Test func theTotalsAreIdentical() async throws {
    let old = try await filled()
    let new = try store()
    try await new.restore(GarageBackup(await backup(of: old)))
    for (before, after) in zip(try await old.contents().histories, try await new.contents().histories) {
      let (a, b) = (VehicleAnalysis(before), VehicleAnalysis(after))
      #expect(a.spend() == b.spend())
      #expect(a.runningCost() == b.runningCost())
      #expect(a.energyCost() == b.energyCost())
      #expect(a.mileage.average == b.mileage.average)
      #expect(a.kilometers(in: nil) == b.kilometers(in: nil))
    }
  }

  @Test func restoringTwiceAddsNothing() async throws {
    let store = try await filled()
    let backup = try GarageBackup(await backup(of: store))
    let before = try await store.contents()
    try await store.restore(backup)
    try await store.restore(backup)
    let after = try await store.contents()
    let counts = [before, after].map { contents in contents.histories.map { $0.energyEntries.count } }
    #expect(counts[0] == counts[1])
    #expect(after.paymentRecords.count == before.paymentRecords.count)
    #expect(after.attachments.count == 1)
  }

  @Test func whatWasDeletedComesBackAndWhatIsNewStays() async throws {
    let store = try await filled()
    let backup = try GarageBackup(await backup(of: store))
    let vehicle = try #require(try await store.vehicles().first { $0.archivedAt == nil })
    clock.advance(3_600)
    let newer = fill(vehicle, day: 40, odometer: 1_000)
    try await store.save([newer])
    let deleted = try #require(try await store.history(of: vehicle.id)?.energyEntries.first)
    try await store.delete([deleted])

    try await store.restore(backup)
    let entries = try await store.history(of: vehicle.id)?.energyEntries.map(\.id) ?? []
    #expect(entries.contains(deleted.id))
    #expect(entries.contains(newer.id))
  }

  /// A round trip through text must not move a time or lose a digit.
  @Test func numbersAndTimesAreExact() async throws {
    let old = try store()
    let vehicle = car()
    var entries: [EnergyEntry] = []
    for index in 0..<1_000 {
      var entry = fill(vehicle, odometer: Decimal(7_000 + index), liters: d("1.\(index)00000000\(index % 9 + 1)"))
      entry.moment.date = Date(timeIntervalSince1970: 1_767_225_600 + Double(index) + Double(index) / 1000)
      entries.append(entry)
    }
    try await old.save([vehicle] + entries)
    let new = try store()
    try await new.restore(GarageBackup(await backup(of: old)))
    let before = try #require(try await old.history(of: vehicle.id))
    let after = try #require(try await new.history(of: vehicle.id))
    #expect(after == before)
    let (typed, stored) = (entries.map { $0.quantity }, after.energyEntries.map { $0.quantity })
    #expect(stored == typed)
  }

  @Test func itIsOneReadableFile() async throws {
    let data = try await backup(of: filled())
    let object = try JSONSerialization.jsonObject(with: data)
    let json = try #require(object as? [String: Any])
    let version = json["version"] as? Int
    #expect(version == 2)
    let counts = ["vehicles", "energyEntries", "files"].map { name in (json[name] as? [Any] ?? []).count }
    #expect(counts == [2, 2, 1])
    let readings = try #require(json["odometerReadings"] as? [[String: Any]])
    let kinds = readings.map { reading in (reading["kind"] as? [String: Any] ?? [:]).keys.sorted() }
    #expect(Set(kinds) == [["reading"], ["newStart", "oldFinal"]])
  }

  @Test func theLinkToThePumpIsInTheBackup() async throws {
    let backup = try GarageBackup(await backup(of: filled()))
    #expect(backup.records.compactMap { ($0 as? EnergyEntry)?.stationPlaceID } == ["I63802885C8189B2B"])
  }

  /// People keep these files for years, so one from before the link must still open.
  @Test func aBackupFromBeforeTheLinkStillOpens() async throws {
    let old = try await filled()
    let text = String(decoding: try await backup(of: old), as: UTF8.self)
    let before = text.replacing(/,"stationPlaceID":"[^"]*"/, with: "")
    #expect(before != text)

    let new = try store()
    try await new.restore(GarageBackup(Data(before.utf8)))
    let entries = try await new.contents().histories.flatMap(\.energyEntries)
    #expect(entries.count == 2)
    #expect(entries.allSatisfy { $0.stationPlaceID == nil && $0.station == "Highway" })
  }

  /// A deleted record is not in the backup, so nothing in it may still point there. A new phone would refuse the whole file.
  @Test func aBackupMadeAfterDeletingStillRestores() async throws {
    let old = try await filled()
    let contents = try await old.contents()
    let plan = try #require(contents.histories.flatMap(\.servicePlans).first)
    let paidFor = try #require(contents.paymentRecords.first?.expenseID)
    let expense = try #require(contents.histories.flatMap(\.expenses).first { $0.id == paidFor })
    try await old.delete([plan, expense])

    let new = try store()
    try await new.restore(GarageBackup(await backup(of: old)))
    let after = try await new.contents()
    #expect(after.histories.flatMap(\.serviceItems).map(\.planID) == [nil])
    #expect(after.histories.flatMap(\.serviceItems).map(\.customName) == ["Wipers"])
    #expect(after.paymentRecords.map(\.expenseID) == [nil])
    #expect(after.paymentRecords.map(\.status) == contents.paymentRecords.map(\.status))
  }

  @Test func photosOfADeletedVehicleStayOut() async throws {
    let store = try await filled()
    let vehicle = try #require(try await store.vehicles().first { $0.archivedAt == nil })
    try await store.delete([vehicle])
    let backup = try GarageBackup(await backup(of: store))
    #expect(backup.vehicles.count == 1)
    #expect(backup.records.count { $0 is VehicleCore.Attachment } == 0)
    #expect(backup.files.isEmpty)
  }

  /// Every kind of owner. A photo that is left out is lost on the new phone.
  @Test func photosOfEveryKindOfOwnerAreIn() async throws {
    let store = try store()
    let vehicle = car()
    let entry = fill(vehicle)
    let expense = Expense(vehicleID: vehicle.id, moment: moment(4), category: .service, title: "", amount: Money(100, "INR"))
    let document = VehicleDocument(vehicleID: vehicle.id, type: .insurance)
    try await store.save([vehicle, entry, expense, document])
    let owners: [AttachmentOwner: UUID] = [.vehicle: vehicle.id, .energyEntry: entry.id, .expense: expense.id, .document: document.id]
    for type in AttachmentOwner.allCases {
      let owner = try #require(owners[type])
      try await store.save(Attachment(ownerType: type, ownerID: owner, fileName: "a.jpg", contentType: "image/jpeg", byteCount: 2_000), file: photo)
    }
    let backup = try GarageBackup(await backup(of: store))
    #expect(backup.files.count == AttachmentOwner.allCases.count)
  }

  @Test func theSummaryCountsWhatIsInside() async throws {
    let backup = try GarageBackup(await backup(of: filled()))
    #expect(backup.vehicles.count == 2)
    #expect(backup.entryCount == 7)
    #expect(backup.documentCount == 1)
    #expect(backup.files.count == 1)
  }

  @Test(arguments: ["", "hello", "{}", "[]", #"{"format":"other","version":1}"#])
  func anotherFileIsRefused(_ text: String) {
    #expect(throws: GarageBackup.ReadError.notABackup) { try GarageBackup(Data(text.utf8)) }
  }

  @Test func aBackupOfANewerAppSaysSo() async throws {
    let data = try await backup(of: filled())
    let newer = String(decoding: data, as: UTF8.self).replacing(#""version":2"#, with: #""version":3"#)
    #expect(throws: GarageBackup.ReadError.newerVersion) { try GarageBackup(Data(newer.utf8)) }
  }

  @Test func aBackupWithABrokenLinkChangesNothing() async throws {
    let old = try await filled()
    var changed = try GarageBackup(await backup(of: old))
    changed.records.removeAll { $0 is Vehicle }
    let broken = changed
    let new = try store()
    await #expect(throws: (any Error).self) { try await new.restore(broken) }
    let contents = try await new.contents()
    #expect(contents.categories.isEmpty)
  }
}
