#if DEBUG
import Foundation
import VehicleCore

/// What a scenario is made from. The same options always give the same records, IDs included.
public struct FixtureOptions: Sendable {
  public static let defaultSeed: UInt64 = 11

  /// Every date in a scenario counts from here.
  public var now: Moment
  /// Units and currency.
  public var region: RegionDefaults
  /// Another seed gives other figures and other vehicles, with the same story.
  public var seed: UInt64

  public init(now: Moment, region: RegionDefaults, seed: UInt64 = defaultSeed) {
    self.now = now
    self.region = region
    self.seed = seed
  }
}

/// The records of one made-up garage, ready for `GarageStore.save` or, without a database, for `VehicleAnalysis`.
public struct Fixture: Sendable {
  public let options: FixtureOptions
  public let records: [any VehicleRecord]

  public func all<Record: VehicleRecord>(_ type: Record.Type = Record.self) -> [Record] { records.compactMap { $0 as? Record } }

  /// Grouped and sorted the way the store returns them.
  public var histories: [VehicleHistory] {
    let readings = Dictionary(grouping: all(OdometerReading.self), by: \.vehicleID)
    let entries = Dictionary(grouping: all(EnergyEntry.self), by: \.vehicleID)
    let expenses = Dictionary(grouping: all(Expense.self), by: \.vehicleID)
    let items = Dictionary(grouping: all(ServiceRecordItem.self), by: \.expenseID)
    let plans = Dictionary(grouping: all(ServicePlan.self), by: \.vehicleID)
    let vehicles = all(Vehicle.self).sorted { ($0.stamp.createdAt, $0.id.uuidString) < ($1.stamp.createdAt, $1.id.uuidString) }
    return vehicles.map { vehicle in
      let costs = (expenses[vehicle.id] ?? []).sorted { $0.moment.date < $1.moment.date }
      return VehicleHistory(
        vehicle: vehicle, readings: (readings[vehicle.id] ?? []).sorted { $0.moment.date < $1.moment.date },
        energyEntries: (entries[vehicle.id] ?? []).sorted { $0.moment.date < $1.moment.date }, expenses: costs,
        serviceItems: costs.flatMap { items[$0.id] ?? [] }, servicePlans: plans[vehicle.id] ?? [])
    }
  }

  /// What the Due tab lists on the day of the fixture.
  public var due: [DueItem] {
    DueItem.list(
      histories.filter { $0.vehicle.archivedAt == nil }.map(VehicleAnalysis.init), documents: all(), payments: all(), records: all(),
      loans: all(Loan.self).map { LoanReport($0, entries: all(), today: options.now.localDate) }, today: options.now.localDate)
  }
}
#endif
