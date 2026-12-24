import Foundation

/// One sentence above a chart, chosen by fixed rules. The screen puts it into words.
///
/// Changes are fractions: 0.06 means 6% more.
public enum Finding: Hashable, Sendable {
  /// Positive means the last tank went further than usual, in every unit.
  case lastTank(change: Decimal)
  case lastTankUsual
  case topSpend(EntryKind, share: Decimal)
  /// Energy as a share of all running costs.
  case energyShare(Decimal)
  case price(change: Decimal)
  case priceSteady
  /// The last whole month against the one before.
  case distance(month: CalendarDate, change: Decimal)

  /// Smaller changes than this are normal and not worth a claim.
  private static let noise: Decimal = .exact("0.02")

  static func mileage(latest: MileageSegment?, average: Economy?) -> Finding? {
    guard let latest = latest?.economy, let average else { return nil }
    let change = latest.improvement(over: average)
    return abs(change) < noise ? .lastTankUsual : .lastTank(change: change)
  }

  static func energyShare(energy: DistanceCost?, running: DistanceCost?) -> Finding? {
    guard let energy, let running, running.total.minorUnits > 0 else { return nil }
    return .energyShare(Decimal(energy.total.minorUnits) / Decimal(running.total.minorUnits))
  }

  static func price(_ prices: [StatsReport.Price]) -> Finding? {
    guard prices.count > 1, let first = prices.first, let last = prices.last, first.perUnit > 0 else { return nil }
    let change = last.perUnit / first.perUnit - 1
    return abs(change) < .exact("0.005") ? .priceSteady : .price(change: change)
  }

  static func distance(_ months: [StatsReport.Month], today: CalendarDate) -> Finding? {
    let whole = months.filter { $0.start < today.startOfMonth }.suffix(2)
    guard whole.count == 2, let before = whole.first, let last = whole.last, before.kilometers > 0, last.kilometers > 0 else {
      return nil
    }
    return .distance(month: last.start, change: last.kilometers / before.kilometers - 1)
  }
}
