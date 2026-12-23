import Foundation
import VehicleCore

/// A stored value this version of the app cannot read.
public struct UnreadableValue: Error, Equatable {
  public let column: String
  public let value: String
}

/// Decimals are plain text such as `45.250`. SQLite has no exact decimal type.
enum DecimalText {
  static func encode(_ value: Decimal) -> String { value.description }

  static func decode(_ text: String, _ column: String) throws -> Decimal {
    guard let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else {
      throw UnreadableValue(column: column, value: text)
    }
    return value
  }
}

func decode<Value: RawRepresentable<String>>(_ text: String, _ column: String) throws -> Value {
  guard let value = Value(rawValue: text) else { throw UnreadableValue(column: column, value: text) }
  return value
}

func decodeDate(_ text: String, _ column: String) throws -> CalendarDate {
  guard let date = CalendarDate(text) else { throw UnreadableValue(column: column, value: text) }
  return date
}

func decodeDistance(_ value: String, _ unit: String, _ column: String) throws -> Distance {
  Distance(try DecimalText.decode(value, column), try decode(unit, column))
}

func decodeDistance(_ value: String?, _ unit: String?, _ column: String) throws -> Distance? {
  guard let value, let unit else { return nil }
  return try decodeDistance(value, unit, column) as Distance
}

func decodeQuantity(_ value: String?, _ unit: String?, _ column: String) throws -> Quantity? {
  guard let value, let unit else { return nil }
  return Quantity(try DecimalText.decode(value, column), try decode(unit, column))
}
