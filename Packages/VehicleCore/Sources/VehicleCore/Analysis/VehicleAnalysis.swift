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
  /// Fills in the order of the odometer timeline, without deleted ones.
  let entries: [EnergyEntry]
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

  /// The newest odometer reading.
  public var odometer: Distance? { timeline.points.last?.reading }

  /// The newest fill or charge of this kind, to start the next one from.
  public func lastEntry(of source: EnergySource) -> EnergyEntry? { entries.last { $0.source == source } }

  public func kilometers(in period: DateInterval?) -> Decimal {
    if let period { return timeline.kilometers(in: period) ?? 0 }
    guard let first = timeline.points.first, let last = timeline.points.last else { return 0 }
    return last.kilometers - first.kilometers
  }

  /// Everything spent, the first fill included.
  public func spend(in period: DateInterval? = nil) -> CurrencyTotals {
    CurrencyTotals(history.logItems.filter { period?.includes($0.moment) ?? true }.compactMap(\.amount))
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
    func isInPeriod(_ moment: Moment) -> Bool { period?.includes(moment) ?? true }
    var totals = CurrencyTotals()
    for entry in entries where !openingFills.contains(entry.id) && isInPeriod(entry.moment) { totals.add(entry.total) }
    if includingExpenses {
      for expense in history.expenses where !expense.isDeleted && isInPeriod(expense.moment) { totals.add(expense.amount) }
    }
    return DistanceCost(totals, in: history.vehicle.currency, kilometers: kilometers(in: period))
  }
}
