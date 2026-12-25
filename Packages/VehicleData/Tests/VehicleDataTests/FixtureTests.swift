import Foundation
import GarageFixtures
import Testing
import VehicleCore
import VehicleData

/// The made-up garages go through the real database, with its keys and rules.
@Suite struct FixtureTests {
  private static func make(_ scenario: FixtureScenario, seed: UInt64 = FixtureOptions.defaultSeed) -> Fixture {
    let now = Moment(date: CalendarDate("2026-12-24")!.start(in: .gmt).addingTimeInterval(43_200), timeZoneID: "GMT")
    return scenario.make(FixtureOptions(now: now, region: RegionDefaults(locale: Locale(identifier: "en_IN")), seed: seed))
  }

  /// Without the time of saving, which the store fills in.
  private static func plain(_ histories: [VehicleHistory]) -> [VehicleHistory] {
    func clean<Record: VehicleRecord>(_ records: [Record]) -> [Record] {
      records.map {
        var record = $0
        record.stamp = .unsaved
        return record
      }.sorted { $0.id.uuidString < $1.id.uuidString }
    }
    return histories.map {
      VehicleHistory(
        vehicle: clean([$0.vehicle])[0], readings: clean($0.readings), energyEntries: clean($0.energyEntries), expenses: clean($0.expenses),
        serviceItems: clean($0.serviceItems), servicePlans: clean($0.servicePlans))
    }
  }

  @Test(arguments: FixtureScenario.all.map(\.id))
  func theStoreKeepsEveryRecord(_ id: String) async throws {
    let fixture = Self.make(try #require(FixtureScenario.named(id)))
    let store = try SQLiteGarageStore.inMemory()
    try await store.save(fixture.records)
    // The same scenario again changes nothing, because its IDs are the same.
    if id != "large" { try await store.save(fixture.records) }

    let contents = try await store.contents()
    #expect(Self.plain(contents.histories) == Self.plain(fixture.histories))
    #expect(contents.documents.count == fixture.all(VehicleDocument.self).count)
    #expect(contents.payments.count == fixture.all(RecurringPayment.self).count)
    #expect(contents.paymentRecords.count == fixture.all(PaymentRecord.self).count)
    #expect(contents.loans.count == fixture.all(Loan.self).count)
    #expect(contents.loanEntries.count == fixture.all(LoanEntry.self).count)
    #expect(contents.categories.count == fixture.all(CustomCategory.self).count)
  }

  @Test func anotherSeedIsAddedToTheFirst() async throws {
    let store = try SQLiteGarageStore.inMemory()
    try await store.save(Self.make(.sample).records)
    try await store.save(Self.make(.sample, seed: 12).records)
    #expect(try await store.contents().vehicles.count == 6)
  }
}
