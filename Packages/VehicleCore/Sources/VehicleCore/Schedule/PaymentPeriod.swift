import Foundation

/// One month, week or year of a recurring payment that nobody has paid or skipped yet.
public struct PaymentPeriod: Hashable, Sendable {
  /// The same name as `PaymentRecord.period`.
  public let name: String
  public let dueOn: CalendarDate
  public let amount: Money
}

extension RecurringPayment {
  /// The period to settle next. An old unpaid one comes before the current one.
  public func nextOpenPeriod(_ records: [PaymentRecord]) -> PaymentPeriod? {
    guard isActive else { return nil }
    let known = recordsByPeriod(records)
    var date = rule.nextDueDate(onOrAfter: rule.start)
    while true {
      if let period = openPeriod(dueOn: date, known) { return period }
      date = rule.nextDueDate(onOrAfter: date.adding(days: 1))
    }
  }

  public func openPeriods(_ records: [PaymentRecord], through last: CalendarDate) -> [PaymentPeriod] {
    guard isActive else { return [] }
    let known = recordsByPeriod(records)
    return rule.dueDates(from: rule.start, through: last).compactMap { openPeriod(dueOn: $0, known) }
  }

  /// How far the time since the last payment has run: 0 just after paying, 1 once the next one is due.
  public func progress(_ records: [PaymentRecord], today: CalendarDate) -> Double {
    guard let open = nextOpenPeriod(records) else { return 0 }
    let lastPaid = recordsByPeriod(records).values.compactMap { $0.status == .paid ? $0.paidOn : nil }.max()
    let start = lastPaid ?? rule.dueDate(before: open.dueOn)
    let end = open.dueOn > start ? open.dueOn : rule.nextDueDate(onOrAfter: start.adding(days: 1))
    return min(max(Double(today.days(since: start)) / Double(end.days(since: start)), 0), 1)
  }

  private func recordsByPeriod(_ records: [PaymentRecord]) -> [String: PaymentRecord] {
    let own = records.filter { $0.recurringPaymentID == id && !$0.isDeleted }
    return Dictionary(own.map { ($0.period, $0) }, uniquingKeysWith: { $1 })
  }

  private func openPeriod(dueOn date: CalendarDate, _ known: [String: PaymentRecord]) -> PaymentPeriod? {
    let name = rule.period(of: date)
    guard let record = known[name] else { return PaymentPeriod(name: name, dueOn: date, amount: amount) }
    guard record.status == .due else { return nil }
    return PaymentPeriod(name: name, dueOn: record.dueOn, amount: record.amount)
  }
}
