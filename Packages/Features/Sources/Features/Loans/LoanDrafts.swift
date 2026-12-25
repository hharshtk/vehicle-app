import Foundation
import Observation
import VehicleCore

/// A loan while it is typed. The instalment gives the interest rate, or the rate gives the instalment.
@MainActor @Observable
final class LoanDraft {
  let vehicleID: UUID
  var lender = ""
  var principal = ""
  var months = ""
  var currency: Currency
  var firstDue: CalendarDate {
    didSet { if !canBeLastDay { isLastDay = false } }
  }
  /// Always the last day of the month, whatever its number.
  var isLastDay = false
  var isAutomatic = true
  var note = ""

  /// Which of the two was typed last. The other one follows from it.
  private(set) var typed = Loan.Field.instalment
  private var typedText = ""
  private let original: Loan?
  private let entries: [LoanEntry]
  /// A recurring payment that this loan takes the place of. It is stopped when the loan is saved.
  private let replaced: RecurringPayment?
  private let context: AppContext
  private let format: Format

  init(_ vehicle: Vehicle, editing report: LoanReport? = nil, replacing payment: RecurringPayment? = nil, context: AppContext, format: Format) {
    vehicleID = vehicle.id
    original = report?.loan
    entries = report?.entries ?? []
    replaced = payment
    (self.context, self.format) = (context, format)
    currency = report?.loan.currency ?? payment?.amount.currency ?? vehicle.currency
    firstDue = report?.loan.firstDue ?? payment?.rule.start ?? context.today
    if let loan = report?.loan {
      (lender, note, isAutomatic) = (loan.lender, loan.note, loan.isAutomatic)
      principal = format.editable(loan.principal.amount, loan.currency.minorDigits)
      months = String(loan.months)
      isLastDay = loan.anchorDay > loan.firstDue.day
      typed = loan.calculatedField == .instalment ? .rate : .instalment
      typedText = typed == .rate ? format.editable(loan.rate) : format.editable(loan.instalment.amount, loan.currency.minorDigits)
    } else if let payment {
      lender = payment.payee
      typedText = format.editable(payment.amount.amount, payment.amount.currency.minorDigits)
      isLastDay = payment.rule.anchorDay > payment.rule.start.day
    }
  }

  var isEditing: Bool { original != nil }
  /// What was already paid is in this currency, so it stays.
  var canChangeCurrency: Bool { entries.isEmpty }

  /// Offered on the 28th, 29th or 30th when that is the last day of its month. The 31st always means the last day.
  var canBeLastDay: Bool { firstDue.day < 31 && firstDue.adding(days: 1).day == 1 }

  // MARK: The two fields that depend on each other

  var instalment: String {
    get { text(.instalment) }
    set { type(newValue, .instalment) }
  }

  var rate: String {
    get { text(.rate) }
    set { type(newValue, .rate) }
  }

  func isCalculated(_ field: Loan.Field) -> Bool { typed != field && !text(field).isEmpty }

  private func type(_ text: String, _ field: Loan.Field) {
    // A field that only takes the focus writes back what it shows. That is no typing.
    guard text != self.text(field) else { return }
    (typed, typedText) = (field, text)
  }

  private func text(_ field: Loan.Field) -> String {
    if field == typed { return typedText }
    return switch field {
    case .instalment: values?.instalment.map { format.editable($0.amount, currency.minorDigits) } ?? ""
    case .rate: values?.rate.map { format.editable($0, 2) } ?? ""
    }
  }

  private var amount: Money? { format.decimal(from: principal).flatMap { $0 > 0 ? Money($0, currency) : nil } }

  private var count: Int? {
    format.decimal(from: months).flatMap { $0 == $0.rounded(0) && (1...480).contains($0) ? NSDecimalNumber(decimal: $0).intValue : nil }
  }

  private var values: (principal: Money, months: Int, instalment: Money?, rate: Decimal?)? {
    guard let amount, let count else { return nil }
    let number = format.decimal(from: typedText)
    switch typed {
    case .instalment:
      let instalment = number.flatMap { $0 > 0 ? Money($0, currency) : nil }
      return (amount, count, instalment, instalment.flatMap { LoanMath.yearlyRate(principal: amount.amount, instalment: $0.amount, months: count) })
    case .rate:
      let rate = number.flatMap { (0...100).contains($0) ? $0 : nil }
      let instalment = rate.flatMap { LoanMath.instalment(principal: amount.amount, yearlyRate: $0, months: count) }
      return (amount, count, instalment.map { Money($0, currency) }, rate)
    }
  }

  // MARK: What comes out of it

  /// Said under the fields when the figures cannot be right.
  var problem: String? {
    guard typed == .instalment, let values, let instalment = values.instalment, values.rate == nil else { return nil }
    let total = Money(instalment.amount * Decimal(values.months), currency)
    guard total.minorUnits < values.principal.minorUnits else { return String(localized: "Please check the amounts. No loan costs this much.") }
    return format.loanWords.lessThanTheLoan(format.money(total))
  }

  func loan() -> Loan? {
    guard let values, let instalment = values.instalment, let rate = values.rate else { return nil }
    let anchorDay = isLastDay && canBeLastDay ? 31 : firstDue.day
    let calculated: Loan.Field = typed == .instalment ? .rate : .instalment
    var loan =
      original
      ?? Loan(
        vehicleID: vehicleID, principal: values.principal, instalment: instalment, months: values.months, rate: rate, firstDue: firstDue,
        isAutomatic: isAutomatic, trackedFrom: isAutomatic ? firstDue : context.today)
    // What the bank took by itself stays paid when the owner goes on by hand.
    if let original, original.isAutomatic, !isAutomatic { loan.trackedFrom = context.today.adding(days: 1) }
    loan.lender = lender.trimmingCharacters(in: .whitespacesAndNewlines)
    loan.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
    (loan.principal, loan.instalment, loan.months, loan.rate) = (values.principal, instalment, values.months, rate)
    (loan.calculatedField, loan.firstDue, loan.anchorDay, loan.isAutomatic) = (calculated, firstDue, anchorDay, isAutomatic)
    return loan
  }

  /// The loan as the dashboard would show it, while it is typed.
  var preview: LoanReport? { loan().map { LoanReport($0, entries: entries, today: context.today) } }

  func records() -> [any VehicleRecord]? {
    guard let loan = loan() else { return nil }
    guard var replaced else { return [loan] }
    replaced.isActive = false
    return [loan, replaced]
  }
}

/// More than the monthly payment, or all that is left.
@MainActor @Observable
final class ExtraDraft {
  /// The loan without the payment that is being edited.
  let report: LoanReport
  var isPayoff: Bool { didSet { if isPayoff != oldValue { suggest() } } }
  var amount = ""
  var fee = ""
  var day: CalendarDate
  var effect = LoanEntry.Effect.shorter
  private let original: LoanEntry?
  private let format: Format

  init(_ report: LoanReport, amount: Money? = nil, isPayoff: Bool = false, editing entry: LoanEntry? = nil, format: Format) {
    self.report = entry.map { entry in LoanReport(report.loan, entries: report.entries.filter { $0.id != entry.id }, today: report.today) } ?? report
    self.format = format
    original = entry
    self.isPayoff = entry.map { $0.kind == .payoff } ?? isPayoff
    day = entry?.on ?? report.today
    if let entry {
      (self.amount, effect) = (format.editable(entry.amount.amount, currency.minorDigits), entry.effect)
      fee = entry.fee.map { format.editable($0.amount, currency.minorDigits) } ?? ""
    } else if let amount {
      self.amount = format.editable(amount.amount, currency.minorDigits)
    } else if isPayoff {
      suggest()
    }
  }

  var isEditing: Bool { original != nil }
  var currency: Currency { report.loan.currency }
  /// The day the loan began, as far as the app knows.
  var earliest: CalendarDate { min(report.loan.firstDue.adding(months: -1), report.today) }

  /// Paying it off starts from the estimate, and the owner types what the lender asks for.
  private func suggest() { amount = isPayoff ? format.editable(report.balance.amount.rounded(0)) : "" }

  private var money: Money? { format.decimal(from: amount).flatMap { $0 > 0 ? Money($0, currency) : nil } }
  private var feeMoney: Money? { format.decimal(from: fee).flatMap { $0 > 0 ? Money($0, currency) : nil } }

  var plan: LoanReport.Plan? {
    guard !isPayoff, let money else { return nil }
    return report.planning(extra: money, effect: effect, fee: feeMoney, on: day)
  }

  var isTooMuch: Bool { !isPayoff && (money.map { $0.minorUnits >= report.balance.minorUnits } ?? false) }

  func entry() -> LoanEntry? {
    let feeIsFine = fee.trimmingCharacters(in: .whitespaces).isEmpty || format.decimal(from: fee) != nil
    guard feeIsFine, let money, isPayoff || !isTooMuch else { return nil }
    return LoanEntry(
      id: original?.id ?? UUID(), loanID: report.id, kind: isPayoff ? .payoff : .extra, on: day, amount: money, fee: feeMoney, effect: effect,
      stamp: original?.stamp ?? .unsaved)
  }
}
