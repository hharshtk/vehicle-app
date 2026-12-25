import Foundation
import VehicleCore

/// What people call the monthly payment of a loan: "EMI" in India and its neighbours, "payment" elsewhere.
///
/// Whole sentences and no loose nouns, because other languages change the words around them.
struct LoanWords: Sendable {
  private let saysEMI: Bool
  private let isIndia: Bool

  init(_ locale: Locale) {
    let region = locale.region?.identifier ?? ""
    isIndia = region == "IN"
    saysEMI = ["IN", "BD", "BT", "LK", "NP", "PK"].contains(region)
  }

  var one: String { saysEMI ? String(localized: "EMI") : String(localized: "Monthly payment") }
  var next: String { saysEMI ? String(localized: "Next EMI") : String(localized: "Next payment") }
  var count: String { saysEMI ? String(localized: "Number of EMIs") : String(localized: "Number of payments") }
  var first: String { saysEMI ? String(localized: "First EMI on") : String(localized: "First payment on") }
  var all: String { saysEMI ? String(localized: "All EMIs") : String(localized: "All payments") }
  var lower: String { saysEMI ? String(localized: "Lower EMI") : String(localized: "Lower payment") }
  var paid: String { saysEMI ? String(localized: "EMI marked as paid") : String(localized: "Payment marked as paid") }
  var afterTheLast: String { saysEMI ? String(localized: "After the last EMI") : String(localized: "After the last payment") }
  var keptApart: String {
    saysEMI
      ? String(localized: "EMIs stay out of your spending and your cost per distance, because they buy the vehicle and do not run it.")
      : String(localized: "Loan payments stay out of your spending and your cost per distance, because they buy the vehicle and do not run it.")
  }

  func left(_ count: Int) -> String {
    switch (saysEMI, count) {
    case (true, 1): String(localized: "1 EMI left")
    case (true, _): String(localized: "\(count) EMIs left")
    case (false, 1): String(localized: "1 payment left")
    case (false, _): String(localized: "\(count) payments left")
    }
  }

  func waiting(_ count: Int) -> String {
    saysEMI ? String(localized: "\(count) EMIs are waiting") : String(localized: "\(count) payments are waiting")
  }

  func alreadyPaid(_ count: Int) -> String {
    switch (saysEMI, count) {
    case (true, 1): String(localized: "1 EMI from before today counts as paid.")
    case (true, _): String(localized: "\(count) EMIs from before today count as paid.")
    case (false, 1): String(localized: "1 payment from before today counts as paid.")
    case (false, _): String(localized: "\(count) payments from before today count as paid.")
    }
  }

  func lessThanTheLoan(_ total: String) -> String {
    saysEMI
      ? String(localized: "These EMIs add up to \(total), which is less than the loan.")
      : String(localized: "These payments add up to \(total), which is less than the loan.")
  }

  func each(_ amount: String) -> String {
    saysEMI ? String(localized: "\(amount) a month instead of your EMI now") : String(localized: "\(amount) a month instead of what you pay now")
  }

  // MARK: After the last one

  func title(_ step: LoanClosingStep) -> String {
    switch step {
    case .letter: isIndia ? String(localized: "Get the NOC from the lender") : String(localized: "Get a letter that nothing is owed")
    case .registration:
      isIndia ? String(localized: "Take the lender off the RC") : String(localized: "Take the lender off the registration")
    case .insurer: String(localized: "Tell your insurer")
    }
  }

  func detail(_ step: LoanClosingStep) -> String {
    switch step {
    case .letter:
      isIndia
        ? String(localized: "It says nothing is owed. Ask for the signed Form 35 as well.")
        : String(localized: "Keep it with the papers of the vehicle.")
    case .registration:
      isIndia
        ? String(localized: "At the RTO or on Parivahan, with the NOC and Form 35.")
        : String(localized: "How it works depends on where you live. The lender can tell you.")
    case .insurer: String(localized: "So that a claim is paid to you and not to the lender.")
    }
  }
}

extension Loan {
  /// The lender, or what it is when no name was typed.
  var name: String { lender.isEmpty ? String(localized: "Vehicle loan") : lender }
}

extension Format {
  var loanWords: LoanWords { LoanWords(locale) }

  /// Without decimals, for what the app works out itself. The lender's figure differs by more than that.
  func wholeMoney(_ money: Money) -> String { self.money(Money(money.amount.rounded(0), money.currency)) }

  /// "9%" or "14.55%"
  func rate(_ percent: Decimal) -> String {
    (percent / 100).formatted(.percent.precision(.fractionLength(0...2)).locale(locale))
  }
}
