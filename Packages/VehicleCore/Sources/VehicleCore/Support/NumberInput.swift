import Foundation

/// Reads a number the way people type it, with a comma or a point, in any script.
public enum NumberInput {
  /// - Parameter decimalSeparator: The separator used by the person's region.
  /// - Returns: `nil` when the text is not one positive number.
  public static func decimal(from text: String, decimalSeparator: String) -> Decimal? {
    var cleaned = ""
    for character in text.trimmingCharacters(in: .whitespacesAndNewlines) {
      if let digit = character.wholeNumberValue, (0...9).contains(digit) {
        cleaned.append(String(digit))
      } else if character == "." || character == "٫" {
        cleaned.append(".")
      } else if character == "," {
        cleaned.append(",")
      } else if !(character.isWhitespace || "'’٬".contains(character)) {
        return nil
      }
    }
    guard cleaned.contains(where: \.isNumber) else { return nil }

    let separators = cleaned.filter { !$0.isNumber }
    guard let last = separators.last else { return Decimal(string: cleaned) }

    let lastIsDecimal: Bool
    if Set(separators).count == 2 {
      // "1.234,5": the last one is the decimal separator, and there can be only one.
      guard separators.filter({ $0 == last }).count == 1 else { return nil }
      lastIsDecimal = true
    } else if separators.count > 1 {
      lastIsDecimal = false  // "1,23,456"
    } else {
      let parts = cleaned.split(separator: last, omittingEmptySubsequences: false)
      let looksGrouped = parts[1].count == 3 && (1...3).contains(parts[0].count) && parts[0] != "0"
      lastIsDecimal = String(last) == decimalSeparator || !looksGrouped
    }

    let digits: String
    if lastIsDecimal, let index = cleaned.lastIndex(of: last) {
      digits = cleaned[..<index].filter(\.isNumber) + "." + cleaned[cleaned.index(after: index)...]
    } else {
      digits = cleaned.filter(\.isNumber)
    }
    return Decimal(string: digits.hasPrefix(".") ? "0" + digits : digits)
  }
}
