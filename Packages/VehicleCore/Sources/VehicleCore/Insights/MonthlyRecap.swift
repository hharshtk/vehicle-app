import Foundation

/// The five cards that look back at one month.
public struct MonthlyRecap: Hashable, Sendable {
  public let vehicle: Vehicle
  /// The first day of the month.
  public let start: CalendarDate
  public let kilometers: Decimal
  public let previousKilometers: Decimal
  public let spend: CurrencyTotals
  public let bestTank: MileageSegment?
  /// The largest single amount in the vehicle's currency.
  public let biggestCost: LogItem?

  /// `nil` when nothing happened that month.
  public init?(_ analysis: VehicleAnalysis, month: CalendarDate, timeZone: TimeZone) {
    start = month.startOfMonth
    let interval = start.month(in: timeZone)
    vehicle = analysis.history.vehicle
    let currency = vehicle.currency
    let items = analysis.history.logItems.filter { interval.includes($0.moment) }
    kilometers = analysis.kilometers(in: interval)
    previousKilometers = analysis.kilometers(in: start.adding(months: -1).month(in: timeZone))
    spend = CurrencyTotals(items.compactMap(\.amount))
    bestTank = analysis.mileage.segments.filter { $0.isValid && interval.includes($0.endedAt) }.best
    biggestCost = items.filter { $0.amount?.currency == currency && ($0.amount?.minorUnits ?? 0) > 0 }
      .max { ($0.amount?.minorUnits ?? 0) < ($1.amount?.minorUnits ?? 0) }
    guard !items.isEmpty else { return nil }
  }
}
