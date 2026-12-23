import Foundation

/// An ISO 4217 currency code.
public struct Currency: RawRepresentable, Hashable, Codable, Sendable, ExpressibleByStringLiteral {
  public let rawValue: String

  public init(rawValue: String) { self.rawValue = rawValue.uppercased() }
  public init(_ code: String) { self.init(rawValue: code) }
  public init(stringLiteral code: String) { self.init(rawValue: code) }

  /// Decimal places in the smallest unit: 0 for yen, 2 for rupees, 3 for Kuwaiti dinar.
  public var minorDigits: Int {
    if Self.withoutDecimals.contains(rawValue) { return 0 }
    return Self.withThreeDecimals.contains(rawValue) ? 3 : 2
  }

  private static let withoutDecimals: Set<String> = [
    "BIF", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW", "PYG", "RWF", "UGX", "VND", "VUV", "XAF", "XOF", "XPF",
  ]
  private static let withThreeDecimals: Set<String> = ["BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND"]
}

/// An amount in the currency's smallest unit.
///
/// There is no `+` on purpose. Use `CurrencyTotals`, which keeps currencies apart.
public struct Money: Hashable, Codable, Sendable {
  public let minorUnits: Int
  public let currency: Currency

  public init(minorUnits: Int, currency: Currency) {
    self.minorUnits = minorUnits
    self.currency = currency
  }

  /// Rounds to the smallest unit of the currency.
  public init(_ amount: Decimal, _ currency: Currency) {
    let scale = Decimal(sign: .plus, exponent: currency.minorDigits, significand: 1)
    self.init(minorUnits: (amount * scale).integer, currency: currency)
  }

  public var amount: Decimal {
    Decimal(sign: minorUnits < 0 ? .minus : .plus, exponent: -currency.minorDigits, significand: Decimal(abs(minorUnits)))
  }
}

/// One subtotal per currency.
public struct CurrencyTotals: Hashable, Sendable {
  private var minorUnits: [Currency: Int] = [:]

  public init(_ amounts: some Sequence<Money> = []) {
    for money in amounts { add(money) }
  }

  public mutating func add(_ money: Money) { minorUnits[money.currency, default: 0] += money.minorUnits }

  public subscript(currency: Currency) -> Money {
    Money(minorUnits: minorUnits[currency] ?? 0, currency: currency)
  }

  public var all: [Money] {
    minorUnits.map { Money(minorUnits: $1, currency: $0) }.sorted { $0.currency.rawValue < $1.currency.rawValue }
  }

  func excluding(_ currency: Currency) -> [Money] { all.filter { $0.currency != currency && $0.minorUnits != 0 } }
}

/// Money divided by distance, in one currency. Anything left out is listed, never converted.
public struct DistanceCost: Hashable, Sendable {
  public let total: Money
  public let kilometers: Decimal
  public let excluded: [Money]

  public func per(_ unit: DistanceUnit) -> Decimal { total.amount / unit.from(kilometers: kilometers) }

  /// `nil` without a positive distance, so nothing divides by zero.
  init?(_ totals: CurrencyTotals, in currency: Currency, kilometers: Decimal?) {
    guard let kilometers, kilometers > 0 else { return nil }
    self.total = totals[currency]
    self.kilometers = kilometers
    self.excluded = totals.excluding(currency)
  }

  init?(total: Money, kilometers: Decimal, excluded: [Money]) {
    guard kilometers > 0 else { return nil }
    self.total = total
    self.kilometers = kilometers
    self.excluded = excluded
  }
}
