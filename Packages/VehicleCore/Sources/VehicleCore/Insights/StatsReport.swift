import Foundation

public enum StatsPeriod: String, CaseIterable, Sendable {
  case month, quarter, year, all

  /// Whole calendar months, ending with the current one. `nil` for all time.
  public func interval(today: CalendarDate, timeZone: TimeZone) -> DateInterval? {
    let months =
      switch self {
      case .month: 1
      case .quarter: 3
      case .year: 12
      case .all: 0
      }
    guard months > 0 else { return nil }
    let end = today.startOfMonth.adding(months: 1)
    return DateInterval(start: end.adding(months: -months).start(in: timeZone), end: end.start(in: timeZone))
  }
}

/// Everything the Stats tab shows for one vehicle and period.
public struct StatsReport: Sendable {
  public struct Slice: Identifiable, Hashable, Sendable {
    public let kind: EntryKind
    public let amount: Money
    /// From 0 to 1.
    public let share: Double
    public var id: EntryKind { kind }
  }

  public struct Month: Identifiable, Hashable, Sendable {
    public let start: CalendarDate
    public let kilometers: Decimal
    public var id: CalendarDate { start }
  }

  public struct Price: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let moment: Moment
    public let source: EnergySource
    /// In the vehicle's own unit and currency.
    public let perUnit: Decimal
  }

  /// All spending in the period, one subtotal per currency.
  public let spend: CurrencyTotals
  /// Spending in the vehicle's currency, largest first.
  public let slices: [Slice]
  /// Amounts in other currencies, which the slices and the running cost leave out.
  public let excluded: [Money]
  public let kilometers: Decimal
  public let runningCost: DistanceCost?
  public let energyCost: DistanceCost?
  /// Tanks with a figure that ended in the period.
  public let tanks: [MileageSegment]
  public let best: MileageSegment?
  public let worst: MileageSegment?
  /// The average of the whole history, which the period is compared with.
  public let average: Economy?
  public let prices: [Price]
  public let months: [Month]

  public let mileageFinding: Finding?
  public let spendFinding: Finding?
  public let costFinding: Finding?
  public let priceFinding: Finding?
  public let distanceFinding: Finding?

  public init(_ analysis: VehicleAnalysis, period: StatsPeriod, today: CalendarDate, timeZone: TimeZone) {
    let interval = period.interval(today: today, timeZone: timeZone)
    let vehicle = analysis.history.vehicle
    let items = analysis.history.logItems.filter { interval?.includes($0.moment) ?? true }

    spend = CurrencyTotals(items.compactMap(\.amount))
    slices = Self.slices(items, in: vehicle.currency)
    excluded = spend.excluding(vehicle.currency)
    kilometers = analysis.kilometers(in: interval)
    runningCost = analysis.runningCost(in: interval)
    energyCost = analysis.energyCost(in: interval)

    tanks = analysis.mileage.segments.filter { $0.isValid && (interval?.includes($0.endedAt) ?? true) }
    best = tanks.best
    worst = tanks.worst
    average = analysis.mileage.average

    prices = items.reversed().compactMap { item in
      guard case .energy(let entry) = item, entry.total.currency == vehicle.currency, entry.unitPrice > 0 else { return nil }
      let unit = vehicle.quantityUnit(for: entry.source)
      let typed = entry.quantity.unit
      let price = typed == unit ? entry.unitPrice : entry.unitPrice / typed.canonicalPerUnit * unit.canonicalPerUnit
      return Price(id: entry.id, moment: entry.moment, source: entry.source, perUnit: price)
    }
    months = Self.months(analysis, interval: interval, today: today, timeZone: timeZone)

    mileageFinding = Finding.mileage(latest: tanks.last, average: average)
    spendFinding = slices.first.map { .topSpend($0.kind, share: Decimal($0.share)) }
    costFinding = Finding.energyShare(energy: energyCost, running: runningCost)
    priceFinding = Finding.price(prices.filter { $0.source == vehicle.primaryEnergy })
    distanceFinding = Finding.distance(months, today: today)
  }

  private static func slices(_ items: [LogItem], in currency: Currency) -> [Slice] {
    var totals: [EntryKind: Int] = [:]
    for item in items {
      guard let amount = item.amount, amount.currency == currency, amount.minorUnits > 0 else { continue }
      totals[item.kind, default: 0] += amount.minorUnits
    }
    let all = totals.values.reduce(0, +)
    return totals.map { kind, units in
      Slice(kind: kind, amount: Money(minorUnits: units, currency: currency), share: Double(units) / Double(all))
    }
    .sorted { ($0.amount.minorUnits, "\($1.kind)") > ($1.amount.minorUnits, "\($0.kind)") }
  }

  private static func months(
    _ analysis: VehicleAnalysis, interval: DateInterval?, today: CalendarDate, timeZone: TimeZone
  ) -> [Month] {
    guard let first = analysis.timeline.points.first, analysis.timeline.points.count > 1 else { return [] }
    var start = CalendarDate(max(first.moment.date, interval?.start ?? first.moment.date), in: timeZone).startOfMonth
    var months: [Month] = []
    while start <= today {
      let kilometers = analysis.kilometers(in: start.month(in: timeZone))
      months.append(Month(start: start, kilometers: kilometers))
      start = start.adding(months: 1)
    }
    return months
  }
}

extension DateInterval {
  /// The end belongs to the next period.
  func includes(_ moment: Moment) -> Bool { moment.date >= start && moment.date < end }
}
