import Foundation
import VehicleCore

/// Turns values into text for this phone's language and region. Nothing else formats numbers.
struct Format: Sendable {
  let locale: Locale

  /// Keeps a number and its unit on one line.
  private static let space = "\u{00A0}"

  func number(_ value: Decimal, _ digits: ClosedRange<Int> = 0...0) -> String {
    value.formatted(.number.precision(.fractionLength(digits)).locale(locale))
  }

  /// For text fields: no grouping, so it can be edited, in the region's own decimal style.
  func editable(_ value: Decimal, _ maximumDigits: Int = 3) -> String {
    value.formatted(.number.grouping(.never).precision(.fractionLength(0...maximumDigits)).locale(locale))
  }

  func decimal(from text: String) -> Decimal? {
    NumberInput.decimal(from: text, decimalSeparator: locale.decimalSeparator ?? ".")
  }

  func percent(_ share: Decimal) -> String {
    share.formatted(.percent.precision(.fractionLength(0)).locale(locale))
  }

  // MARK: Measures

  /// Exactly what was typed, decimals included.
  func distance(_ distance: Distance) -> String {
    number(distance.value, 0...1) + Self.space + distance.unit.symbol
  }

  func distance(_ kilometers: Decimal, in unit: DistanceUnit) -> String {
    number(unit.from(kilometers: kilometers)) + Self.space + unit.symbol
  }

  func quantity(_ quantity: Quantity) -> String {
    number(quantity.value, 0...2) + Self.space + quantity.unit.symbol
  }

  func quantity(canonical value: Decimal, in unit: QuantityUnit) -> String {
    quantity(Quantity((value / unit.canonicalPerUnit).rounded(2), unit))
  }

  /// `nil` when the unit does not fit the fuel.
  func economyValue(_ economy: Economy, in unit: EconomyUnit) -> String? {
    economy.value(in: unit).map { number($0, unit == .whPerKm ? 0...0 : 1...1) }
  }

  func economy(_ economy: Economy, in unit: EconomyUnit) -> String? {
    economyValue(economy, in: unit).map { $0 + Self.space + unit.symbol }
  }

  // MARK: Money

  /// Drops empty decimals: ₹3,120 and ₹3,120.50.
  func money(_ money: Money) -> String {
    let digits = money.currency.minorDigits
    let isWhole = money.amount == money.amount.rounded(0)
    return money.amount.formatted(
      .currency(code: money.currency.rawValue).precision(.fractionLength(isWhole ? 0 : digits)).locale(locale))
  }

  /// "₹" or "€", or the code when the currency has no symbol here.
  func symbol(_ currency: Currency) -> String {
    let zero = Decimal(0).formatted(.currency(code: currency.rawValue).precision(.fractionLength(0)).locale(locale))
    return String(zero.unicodeScalars.filter { !$0.properties.isWhitespace && $0.properties.numericType == nil && $0.properties.generalCategory != .format })
  }

  /// Whether this region writes the symbol before the number, as in ₹500, or after it, as in 500 €.
  func symbolLeads(_ currency: Currency) -> Bool {
    let zero = Decimal(0).formatted(.currency(code: currency.rawValue).precision(.fractionLength(0)).locale(locale))
    return zero.unicodeScalars.first { !$0.properties.isWhitespace && $0.properties.generalCategory != .format }?.properties.numericType == nil
  }

  /// One amount per currency, never added up.
  func money(_ totals: CurrencyTotals, main currency: Currency) -> String {
    let others = totals.all.filter { $0.currency != currency && $0.minorUnits != 0 }
    let main = totals[currency]
    let all = main.minorUnits != 0 || others.isEmpty ? [main] + others : others
    return all.map(money).joined(separator: " + ")
  }

  /// A price per litre or a cost per kilometre, which needs more decimals than an amount.
  func unitPrice(_ value: Decimal, _ currency: Currency, per unit: String) -> String {
    "\(unitPrice(value, currency))/\(unit)"
  }

  /// Only where a label names the unit.
  func unitPrice(_ value: Decimal, _ currency: Currency) -> String {
    let digits = currency.minorDigits
    return value.formatted(
      .currency(code: currency.rawValue).precision(.fractionLength(digits...max(digits, 3))).locale(locale))
  }

  func costPerDistance(_ cost: DistanceCost, in unit: DistanceUnit) -> String {
    "\(costPerDistanceValue(cost, in: unit))/\(unit.symbol)"
  }

  /// Only where a label names the unit.
  func costPerDistanceValue(_ cost: DistanceCost, in unit: DistanceUnit) -> String {
    let digits = max(2, cost.total.currency.minorDigits)
    return cost.per(unit).formatted(
      .currency(code: cost.total.currency.rawValue).precision(.fractionLength(digits)).locale(locale))
  }

  // MARK: Dates

  private func style(_ zone: TimeZone) -> Date.FormatStyle {
    var style = Date.FormatStyle(locale: locale)
    style.timeZone = zone
    return style
  }

  /// "12 Dec", with the year only when it is not this year.
  func day(_ date: CalendarDate, today: CalendarDate) -> String {
    let base = style(.gmt).day().month(.abbreviated)
    return date.start(in: .gmt).formatted(date.year == today.year ? base : base.year())
  }

  func fullDay(_ date: CalendarDate) -> String {
    date.start(in: .gmt).formatted(style(.gmt).day().month(.wide).year())
  }

  func dayAndTime(_ moment: Moment) -> String {
    moment.date.formatted(style(moment.timeZone).day().month(.abbreviated).year().hour().minute())
  }

  /// "December 2026"
  func month(_ date: CalendarDate) -> String {
    date.start(in: .gmt).formatted(style(.gmt).month(.wide).year())
  }

  /// "Dec"
  func shortMonth(_ date: CalendarDate) -> String {
    date.start(in: .gmt).formatted(style(.gmt).month(.abbreviated))
  }

  func monthName(_ date: CalendarDate) -> String {
    date.start(in: .gmt).formatted(style(.gmt).month(.wide))
  }
}
