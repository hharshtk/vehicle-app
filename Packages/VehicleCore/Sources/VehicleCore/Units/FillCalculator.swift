import Foundation

/// Works out the third of quantity, price and total from the last two that were edited.
public struct FillCalculator: Hashable, Sendable {
  public enum Field: String, Codable, CaseIterable, Sendable { case quantity, unitPrice, total }

  public let currency: Currency
  public private(set) var quantity: Decimal?
  public private(set) var unitPrice: Decimal?
  public private(set) var total: Decimal?
  /// The field the app filled in, to be marked as calculated.
  public private(set) var calculated: Field?
  /// Typed fields, oldest first. Never more than two.
  private var typed: [Field] = []

  /// - Parameter lastPrice: Price from the previous fill. It gives way to anything typed later.
  public init(currency: Currency, lastPrice: Decimal? = nil) {
    self.currency = currency
    if let lastPrice { enter(lastPrice, for: .unitPrice) }
  }

  /// Pass `nil` when the person clears the field.
  public mutating func enter(_ value: Decimal?, for field: Field) {
    typed.removeAll { $0 == field }
    self[field] = value
    if value != nil { typed.append(field) }
    if typed.count > 2 { typed.removeFirst() }
    recalculate()
  }

  private mutating func recalculate() {
    calculated = nil
    for field in Field.allCases where !typed.contains(field) { self[field] = nil }
    guard typed.count == 2, let missing = Field.allCases.first(where: { !typed.contains($0) }) else { return }
    self[missing] = value(of: missing)
    if self[missing] != nil { calculated = missing }
  }

  private func value(of field: Field) -> Decimal? {
    switch field {
    case .total:
      guard let quantity, let unitPrice else { return nil }
      return (quantity * unitPrice).rounded(currency.minorDigits)
    case .quantity:
      guard let total, let unitPrice, unitPrice > 0 else { return nil }
      return (total / unitPrice).rounded(3)
    case .unitPrice:
      guard let total, let quantity, quantity > 0 else { return nil }
      return (total / quantity).rounded(max(3, currency.minorDigits + 1))
    }
  }

  private subscript(field: Field) -> Decimal? {
    get {
      switch field {
      case .quantity: quantity
      case .unitPrice: unitPrice
      case .total: total
      }
    }
    set {
      switch field {
      case .quantity: quantity = newValue
      case .unitPrice: unitPrice = newValue
      case .total: total = newValue
      }
    }
  }
}
