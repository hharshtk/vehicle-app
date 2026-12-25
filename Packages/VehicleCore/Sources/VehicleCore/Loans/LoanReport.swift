import Foundation

/// Everything the app shows about one loan on one day.
///
/// The lender's own figure can differ a little, because some count interest by the day. So the balance is an estimate,
/// and an entry of the kind `balance` puts it right.
public struct LoanReport: Identifiable, Hashable, Sendable {
  /// One monthly instalment, paid or still to come.
  public struct Line: Identifiable, Hashable, Sendable {
    /// Counts from 1.
    public let number: Int
    public let period: String
    public let dueOn: CalendarDate
    public let payment: Money
    public let interest: Money
    /// The part that makes the loan smaller.
    public let principal: Money
    /// What is still owed after it.
    public let balance: Money
    public let isPaid: Bool
    public var id: String { period }
  }

  /// What was owed at the end of a day.
  public struct Point: Hashable, Sendable {
    public let on: CalendarDate
    public let balance: Money
    /// Still to come, if every instalment is paid as planned.
    public let isAhead: Bool
  }

  public let loan: Loan
  /// Without deleted ones.
  public let entries: [LoanEntry]
  public let today: CalendarDate
  /// By due date.
  public let lines: [Line]
  /// Left to pay today.
  public let balance: Money
  /// The current monthly payment. An extra payment may have lowered it.
  public let instalment: Money
  /// Everything paid so far, without fees.
  public let paid: Money
  public let fees: Money
  /// Interest in the instalments that are still to come.
  public let interestAhead: Money
  /// The day of the last instalment. `nil` when it is over, or when the instalments do not even cover the interest.
  public let endsOn: CalendarDate?
  public let finishedOn: CalendarDate?
  /// From the day of the loan to its end.
  public let points: [Point]

  public var id: UUID { loan.id }
  public var isFinished: Bool { balance.minorUnits == 0 }
  /// How much smaller the loan is than it was.
  public var repaid: Money { money(loan.principal.minorUnits - balance.minorUnits) }
  /// Everything paid that did not make the loan smaller.
  public var interestPaid: Money { money(paid.minorUnits - repaid.minorUnits) }
  public var paidCount: Int { lines.count(where: \.isPaid) }
  public var openCount: Int { lines.count - paidCount }
  /// From 0 to 1, by amount.
  public var progress: Double {
    guard loan.principal.minorUnits > 0 else { return 0 }
    return min(max(Double(repaid.minorUnits) / Double(loan.principal.minorUnits), 0), 1)
  }
  /// The instalment to pay next. An old unpaid one comes first.
  public var next: Line? { lines.first { !$0.isPaid } }
  public var overdue: [Line] { lines.filter { !$0.isPaid && $0.dueOn < today } }

  /// The month in which no more than half of the loan is left, if that is still to come.
  public var halfwayOn: CalendarDate? {
    let half = loan.principal.minorUnits / 2
    guard balance.minorUnits > half else { return nil }
    return lines.first { !$0.isPaid && $0.balance.minorUnits <= half }?.dueOn
  }

  /// How many instalments extra payments have made unnecessary.
  public var instalmentsAhead: Int { entries.contains { $0.kind == .extra } ? max(loan.months - lines.count, 0) : 0 }

  private func money(_ minorUnits: Int) -> Money { Money(minorUnits: minorUnits, currency: loan.currency) }

  /// Longer than any vehicle loan. Keeps a mistyped one from running on.
  private static let longest = 1_200

  public init(_ loan: Loan, entries all: [LoanEntry], today: CalendarDate) {
    let entries = all.filter { $0.loanID == loan.id && !$0.isDeleted }
    var ledger = Ledger(loan)
    let recorded = Dictionary(
      entries.compactMap { entry in entry.kind == .instalment ? entry.period.map { ($0, entry) } : nil }, uniquingKeysWith: { $1 })

    // What has happened, in the order it happened. On the same day a statement already knows of the instalment.
    var events = entries.filter { $0.kind != .instalment }.map { Event(on: $0.on, rank: 1, at: $0.stamp.createdAt, what: .entry($0)) }
    let lastRecorded = recorded.values.map(\.on).max() ?? loan.firstDue
    var slots: [Slot] = []
    var date = loan.firstDue
    let lastKnown = max(today, loan.trackedFrom, lastRecorded).adding(months: 1)
    while slots.count < Self.longest, date <= lastKnown || slots.count < recorded.count {
      let slot = Slot(number: slots.count + 1, period: loan.rule.period(of: date), dueOn: date)
      slots.append(slot)
      if let entry = recorded[slot.period] {
        events.append(Event(on: entry.on, rank: 1, at: entry.stamp.createdAt, what: .instalment(slot, entry.amount)))
      } else if date <= today, date < loan.trackedFrom || loan.isAutomatic {
        events.append(Event(on: date, rank: 0, at: .distantPast, what: .instalment(slot, nil)))
      }
      date = loan.rule.nextDueDate(onOrAfter: date.adding(days: 1))
    }
    for event in events.sorted(by: { ($0.on, $0.rank, $0.at) < ($1.on, $1.rank, $1.at) }) { ledger.add(event) }

    balance = Money(minorUnits: ledger.balance, currency: loan.currency)
    paid = Money(minorUnits: ledger.paid, currency: loan.currency)
    fees = Money(minorUnits: ledger.fees, currency: loan.currency)
    instalment = Money(minorUnits: ledger.instalment, currency: loan.currency)
    finishedOn = ledger.balance == 0 ? ledger.points.last?.on : nil

    // What is still to come, if everything goes as planned.
    let settled = Set(ledger.lines.map(\.period))
    var (index, isStuck, ahead) = (0, false, 0)
    date = loan.firstDue
    while ledger.balance > 0, index < Self.longest {
      let slot = Slot(number: index + 1, period: loan.rule.period(of: date), dueOn: date)
      if !settled.contains(slot.period) {
        let line = ledger.pay(slot, amount: nil, on: max(date, today), isPaid: false)
        ahead += line.interest.minorUnits
        if line.principal.minorUnits <= 0 {
          isStuck = true
          break
        }
      }
      index += 1
      date = loan.rule.nextDueDate(onOrAfter: date.adding(days: 1))
    }
    interestAhead = Money(minorUnits: ahead, currency: loan.currency)
    lines = ledger.lines.sorted { $0.dueOn < $1.dueOn }
    endsOn = isStuck || ledger.balance > 0 ? nil : lines.last { !$0.isPaid }?.dueOn
    points = ledger.points
    self.loan = loan
    self.entries = entries
    self.today = today
  }

  private struct Slot {
    let number: Int
    let period: String
    let dueOn: CalendarDate
  }

  private struct Event {
    enum What { case instalment(Slot, Money?), entry(LoanEntry) }
    let on: CalendarDate
    let rank: Int
    let at: Date
    let what: What
  }

  /// Walks through a loan month by month, in whole minor units.
  private struct Ledger {
    let currency: Currency
    let months: Int
    let monthlyRate: Decimal
    var balance: Int
    var instalment: Int
    var paid = 0
    var fees = 0
    var lines: [Line] = []
    var points: [Point]

    init(_ loan: Loan) {
      (currency, months, monthlyRate) = (loan.currency, loan.months, loan.rate / 1200)
      (balance, instalment) = (loan.principal.minorUnits, loan.instalment.minorUnits)
      points = [Point(on: loan.firstDue.adding(months: -1), balance: loan.principal, isAhead: false)]
    }

    mutating func add(_ event: Event) {
      // An automatic instalment after the end was never taken.
      guard balance > 0 else { return }
      switch event.what {
      case .instalment(let slot, let amount):
        let line = pay(slot, amount: amount, on: event.on, isPaid: true)
        paid += line.payment.minorUnits
      case .entry(let entry):
        switch entry.kind {
        case .extra:
          balance -= min(entry.amount.minorUnits, balance)
          paid += entry.amount.minorUnits
          if entry.effect == .lower, balance > 0 { lowerInstalment() }
        case .payoff:
          balance = 0
          paid += entry.amount.minorUnits
        case .balance: balance = max(entry.amount.minorUnits, 0)
        case .instalment: break
        }
        fees += entry.fee?.minorUnits ?? 0
        points.append(Point(on: event.on, balance: Money(minorUnits: balance, currency: currency), isAhead: false))
      }
    }

    @discardableResult
    mutating func pay(_ slot: Slot, amount: Money?, on day: CalendarDate, isPaid: Bool) -> Line {
      let interest = (Decimal(balance) * monthlyRate).integer
      var payment = amount?.minorUnits ?? min(instalment, balance + interest)
      var principal = min(max(payment - interest, 0), balance)
      // Rounding leaves a little at the end. It joins the last instalment instead of making one more.
      if balance - principal > 0, (balance - principal) * 20 < instalment, principal > 0 {
        if amount == nil { payment += balance - principal }
        principal = balance
      }
      balance -= principal
      let line = Line(
        number: slot.number, period: slot.period, dueOn: slot.dueOn, payment: money(payment), interest: money(payment - principal),
        principal: money(principal), balance: money(balance), isPaid: isPaid)
      lines.append(line)
      points.append(Point(on: day, balance: line.balance, isAhead: !isPaid))
      return line
    }

    /// The same end as before, with less to pay each month.
    private mutating func lowerInstalment() {
      let left = max(months - lines.count, 1)
      guard let lower = LoanMath.instalment(principal: Decimal(balance), yearlyRate: monthlyRate * 1200, months: left) else { return }
      instalment = lower.integer
    }

    private func money(_ minorUnits: Int) -> Money { Money(minorUnits: minorUnits, currency: currency) }
  }
}

extension Loan {
  /// The record that says an instalment was paid.
  public func pay(_ line: LoanReport.Line, on day: CalendarDate) -> LoanEntry {
    LoanEntry(loanID: id, kind: .instalment, on: day, amount: line.payment, period: line.period)
  }
}

// MARK: What if

extension LoanReport {
  /// What an extra payment today would change.
  public struct Plan: Hashable, Sendable {
    public let entry: LoanEntry
    /// The loan as it would be.
    public let report: LoanReport
    /// Interest that never has to be paid, less the fee. Negative when the fee is higher.
    public let saved: Money
    public let instalmentsSaved: Int
  }

  /// - Returns: `nil` when it would pay off everything, because then the lender's exact figure counts.
  public func planning(extra amount: Money, effect: LoanEntry.Effect = .shorter, fee: Money? = nil, on day: CalendarDate? = nil) -> Plan? {
    guard amount.currency == loan.currency, amount.minorUnits > 0, amount.minorUnits < balance.minorUnits, endsOn != nil else { return nil }
    var entry = LoanEntry(loanID: loan.id, kind: .extra, on: day ?? today, amount: amount, fee: fee, effect: effect)
    // After everything else of that day.
    entry.stamp.createdAt = .distantFuture
    let after = LoanReport(loan, entries: entries + [entry], today: today)
    entry.stamp = .unsaved
    // Everything ever paid, so a payment dated in the past compares fairly too.
    let before = interestPaid.minorUnits + interestAhead.minorUnits
    let then = after.interestPaid.minorUnits + after.interestAhead.minorUnits + (fee?.minorUnits ?? 0)
    return Plan(entry: entry, report: after, saved: money(before - then), instalmentsSaved: lines.count - after.lines.count)
  }

  /// Round amounts of about 5, 10 and 25% of what is left.
  public var suggestedExtras: [Money] {
    guard endsOn != nil else { return [] }
    var amounts: [Money] = []
    for percent in [5, 10, 25] as [Decimal] {
      let amount = Money(Self.roundedDown(balance.amount * percent / 100), loan.currency)
      if amount.minorUnits > 0, amounts.last != amount { amounts.append(amount) }
    }
    return amounts
  }

  /// To 1, 2 or 5 with zeros, the way people think of an amount.
  private static func roundedDown(_ value: Decimal) -> Decimal {
    guard value >= 1 else { return 0 }
    var step: Decimal = 1
    while step * 10 <= value { step *= 10 }
    return value >= step * 5 ? step * 5 : value >= step * 2 ? step * 2 : step
  }
}
