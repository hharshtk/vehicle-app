import Foundation

/// Everything stored about one vehicle.
public struct VehicleHistory: Hashable, Codable, Sendable {
  public var vehicle: Vehicle
  public var readings: [OdometerReading]
  public var energyEntries: [EnergyEntry]
  public var expenses: [Expense]
  public var serviceItems: [ServiceRecordItem]
  public var servicePlans: [ServicePlan]

  public init(
    vehicle: Vehicle, readings: [OdometerReading] = [], energyEntries: [EnergyEntry] = [], expenses: [Expense] = [],
    serviceItems: [ServiceRecordItem] = [], servicePlans: [ServicePlan] = []
  ) {
    self.vehicle = vehicle
    self.readings = readings
    self.energyEntries = energyEntries
    self.expenses = expenses
    self.serviceItems = serviceItems
    self.servicePlans = servicePlans
  }
}

/// The one place screens ask for mileage, cost and due dates.
///
/// Built from the whole history each time, so an edit in the past always corrects what follows.
public struct VehicleAnalysis: Sendable {
  public let history: VehicleHistory
  public let timeline: OdometerTimeline
  public let mileage: MileageReport
  private let entries: [EnergyEntry]
  private let openingFills: Set<UUID>

  public init(_ history: VehicleHistory) {
    self.history = history
    timeline = OdometerTimeline(history)
    let order = Dictionary(
      timeline.points.enumerated().map { ($1.recordID, $0) }, uniquingKeysWith: { first, _ in first })
    entries = history.energyEntries.filter { !$0.isDeleted }.sorted { order[$0.id, default: 0] < order[$1.id, default: 0] }
    mileage = MileageReport(entries: entries, vehicle: history.vehicle, timeline: timeline)

    var seen: Set<EnergySource> = []
    openingFills = Set(entries.filter { seen.insert($0.source).inserted }.map(\.id))
  }

  /// All spending ÷ distance, for a period or for the whole history.
  ///
  /// The first fill of each fuel is left out: it replaces fuel burnt before tracking began.
  public func runningCost(in period: DateInterval? = nil) -> DistanceCost? {
    cost(in: period, includingExpenses: true)
  }

  /// Energy alone ÷ distance. This is what a vehicle with two energy sources shows in place of mileage.
  public func energyCost(in period: DateInterval? = nil) -> DistanceCost? {
    cost(in: period, includingExpenses: false)
  }

  private func cost(in period: DateInterval?, includingExpenses: Bool) -> DistanceCost? {
    guard let first = timeline.points.first, let last = timeline.points.last else { return nil }
    let kilometers = period.map { timeline.kilometers(in: $0) } ?? (last.kilometers - first.kilometers)
    func isInPeriod(_ moment: Moment) -> Bool {
      guard let period else { return true }
      return moment.date >= period.start && moment.date < period.end
    }
    var totals = CurrencyTotals()
    for entry in entries where !openingFills.contains(entry.id) && isInPeriod(entry.moment) { totals.add(entry.total) }
    if includingExpenses {
      for expense in history.expenses where !expense.isDeleted && isInPeriod(expense.moment) { totals.add(expense.amount) }
    }
    return DistanceCost(totals, in: history.vehicle.currency, kilometers: kilometers)
  }
}
