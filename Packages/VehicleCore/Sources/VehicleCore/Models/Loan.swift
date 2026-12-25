import Foundation

/// Money borrowed for a vehicle and paid back in equal monthly instalments.
///
/// Kept apart from expenses on purpose: an instalment buys the vehicle, so it never counts as a cost of driving it.
public struct Loan: VehicleRecord {
  /// Which of the two was worked out from the other.
  public enum Field: String, Codable, CaseIterable, Sendable { case instalment, rate }

  public var id: UUID
  public var vehicleID: UUID
  public var lender: String
  /// The amount borrowed.
  public var principal: Money
  /// The monthly payment, in the currency of `principal`.
  public var instalment: Money
  /// How many instalments were agreed.
  public var months: Int
  /// Percent a year on what is still owed: 9.25 is 9.25%.
  public var rate: Decimal
  public var calculatedField: Field?
  public var firstDue: CalendarDate
  /// Day of the month. Kept apart from `firstDue`, so starting in February does not lose the 31st.
  public var anchorDay: Int
  /// The bank takes each instalment by itself, so it counts as paid on its day.
  public var isAutomatic: Bool
  /// Instalments due before this day were paid before the app kept track.
  public var trackedFrom: CalendarDate
  /// What the owner has done after the last instalment.
  public var closingSteps: Set<LoanClosingStep>
  public var note: String
  public var stamp: Stamp

  public init(
    id: UUID = UUID(), vehicleID: UUID, lender: String = "", principal: Money, instalment: Money, months: Int, rate: Decimal,
    calculatedField: Field? = nil, firstDue: CalendarDate, anchorDay: Int? = nil, isAutomatic: Bool, trackedFrom: CalendarDate,
    closingSteps: Set<LoanClosingStep> = [], note: String = "", stamp: Stamp = .unsaved
  ) {
    self.id = id
    self.vehicleID = vehicleID
    self.lender = lender
    self.principal = principal
    self.instalment = instalment
    self.months = months
    self.rate = rate
    self.calculatedField = calculatedField
    self.firstDue = firstDue
    self.anchorDay = anchorDay ?? firstDue.day
    self.isAutomatic = isAutomatic
    self.trackedFrom = trackedFrom
    self.closingSteps = closingSteps
    self.note = note
    self.stamp = stamp
  }

  public var currency: Currency { principal.currency }

  /// The days the instalments are due on, without an end.
  public var rule: RecurrenceRule { RecurrenceRule(frequency: .monthly, start: firstDue, anchorDay: anchorDay) }
}

/// What is left to do once a loan is paid off.
public enum LoanClosingStep: String, Codable, CaseIterable, Sendable {
  /// The lender's letter that nothing is owed.
  case letter
  /// The lender comes off the registration.
  case registration
  /// The lender comes off the insurance.
  case insurer
}

/// Something that happened to a loan.
public struct LoanEntry: VehicleRecord {
  public enum Kind: String, Codable, CaseIterable, Sendable {
    /// One monthly instalment, marked as paid by hand.
    case instalment
    /// More than was agreed, to owe less.
    case extra
    /// The last payment, which ends the loan early.
    case payoff
    /// What the lender says is still owed.
    case balance
  }

  /// What an extra payment changes: the number of instalments, or their amount.
  public enum Effect: String, Codable, CaseIterable, Sendable { case shorter, lower }

  public let id: UUID
  public let loanID: UUID
  public let kind: Kind
  public var on: CalendarDate
  /// What was paid or, for `balance`, what is owed.
  public var amount: Money
  /// Charged by the lender on top of `amount`.
  public var fee: Money?
  public var effect: Effect
  /// The month of an instalment, such as `2027-02`.
  public let period: String?
  public var stamp: Stamp

  public init(
    id: UUID = UUID(), loanID: UUID, kind: Kind, on: CalendarDate, amount: Money, fee: Money? = nil, effect: Effect = .shorter,
    period: String? = nil, stamp: Stamp = .unsaved
  ) {
    // The same month always gives the same ID, so two offline phones make one record.
    self.id = kind == .instalment ? period.map { UUID(namespace: loanID, name: $0) } ?? id : id
    self.loanID = loanID
    self.kind = kind
    self.on = on
    self.amount = amount
    self.fee = fee
    self.effect = effect
    self.period = period
    self.stamp = stamp
  }
}
