import Foundation

/// The formula behind equal monthly instalments, with interest on what is still owed.
public enum LoanMath {
  /// - Parameter yearlyRate: Percent a year.
  /// - Returns: `nil` when there is nothing to pay back or no time to do it.
  public static func instalment(principal: Decimal, yearlyRate: Decimal, months: Int) -> Decimal? {
    guard principal > 0, months > 0, yearlyRate >= 0 else { return nil }
    return payment(principal, monthly: yearlyRate / 1200, months)
  }

  /// The rate that makes these instalments pay back the loan, in percent a year.
  ///
  /// This is the real cost of a loan that was sold with a "flat" rate, which looks about half as high.
  /// - Returns: `nil` when the instalments add up to less than the loan.
  public static func yearlyRate(principal: Decimal, instalment: Decimal, months: Int) -> Decimal? {
    guard principal > 0, months > 0, instalment * Decimal(months) >= principal else { return nil }
    if instalment * Decimal(months) == principal { return 0 }
    // The payment rises with the rate, so halving the range always closes in on it.
    var (low, high): (Decimal, Decimal) = (0, .exact("0.5"))
    guard payment(principal, monthly: high, months) >= instalment else { return nil }
    for _ in 0..<48 {
      let middle = (low + high) / 2
      if payment(principal, monthly: middle, months) < instalment { low = middle } else { high = middle }
    }
    return (high * 1200).rounded(6)
  }

  private static func payment(_ principal: Decimal, monthly: Decimal, _ months: Int) -> Decimal {
    guard monthly > 0 else { return principal / Decimal(months) }
    // Dividing by the growth keeps the numbers small, whatever the rate and the time.
    let shrunk = power(1 / (1 + monthly), months)
    return principal * monthly / (1 - shrunk)
  }

  private static func power(_ base: Decimal, _ exponent: Int) -> Decimal {
    var (result, factor, left): (Decimal, Decimal, Int) = (1, base, exponent)
    while left > 0 {
      if left & 1 == 1 { result *= factor }
      left >>= 1
      if left > 0 { factor *= factor }
    }
    return result
  }
}
