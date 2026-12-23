import Foundation

extension Decimal {
  /// An exact constant. Floating-point literals pass through `Double` and can pick up an error.
  static func exact(_ text: StaticString) -> Decimal {
    guard let value = Decimal(string: "\(text)") else {
      preconditionFailure("Not a decimal: \(text)")
    }
    return value
  }

  /// Rounds halves away from zero, the way receipts do.
  public func rounded(_ places: Int, _ mode: NSDecimalNumber.RoundingMode = .plain) -> Decimal {
    var input = self
    var output = Decimal()
    NSDecimalRound(&output, &input, places, mode)
    return output
  }

  var integer: Int { NSDecimalNumber(decimal: rounded(0)).intValue }
}
