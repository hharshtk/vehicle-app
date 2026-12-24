import Foundation

/// What the one action on each Due row saves: Paid, Renewed or Done.

extension RecurringPayment {
  /// Marks one period as paid. The expense is `nil` when the payment belongs to no single vehicle.
  ///
  /// - Parameter amount: What was paid this time, when it differs from the usual amount.
  public func pay(_ period: PaymentPeriod, amount: Money? = nil, at moment: Moment) -> (record: PaymentRecord, expense: Expense?) {
    let amount = amount ?? period.amount
    let expense = vehicleID.map {
      Expense(vehicleID: $0, moment: moment, category: category, title: purpose, vendor: payee, amount: amount)
    }
    let record = PaymentRecord(
      recurringPaymentID: id, period: period.name, dueOn: period.dueOn, amount: amount, paidOn: moment.localDate, status: .paid,
      expenseID: expense?.id)
    return (record, expense)
  }

  public func skip(_ period: PaymentPeriod) -> PaymentRecord {
    PaymentRecord(recurringPaymentID: id, period: period.name, dueOn: period.dueOn, amount: period.amount, status: .skipped)
  }

  /// Starts a stopped payment again from its next due date, so the time in between is not owed.
  public func resumed(on today: CalendarDate) -> RecurringPayment {
    var payment = self
    payment.isActive = true
    payment.rule.start = rule.nextDueDate(onOrAfter: today)
    return payment
  }

  /// Another amount for this period only.
  public func change(_ period: PaymentPeriod, to amount: Money) -> PaymentRecord {
    PaymentRecord(recurringPaymentID: id, period: period.name, dueOn: period.dueOn, amount: amount)
  }
}

extension DocumentType {
  /// Where the cost of renewing it belongs.
  public var expenseCategory: ExpenseCategory { self == .insurance ? .insurance : .tax }
}

extension VehicleDocument {
  /// Whole years after the current end, and never in the past. A suggestion the owner can change.
  public func nextExpiry(today: CalendarDate) -> CalendarDate {
    guard let expiresOn else { return today.adding(months: 12) }
    var years = 1
    while expiresOn.adding(months: 12 * years) <= today { years += 1 }
    return expiresOn.adding(months: 12 * years)
  }

  /// The same document with its new dates, and what the renewal cost.
  ///
  /// - Parameter title: What the document is called where the owner lives, such as PUC certificate.
  public func renewed(until: CalendarDate, cost: Money?, title: String, at moment: Moment) -> (document: VehicleDocument, expense: Expense?) {
    var document = self
    // A renewal made in time starts when the old one ends.
    document.startsOn = max(expiresOn ?? moment.localDate, moment.localDate)
    document.expiresOn = until
    document.premium = cost ?? premium
    let expense = cost.flatMap { cost in
      cost.minorUnits > 0
        ? Expense(vehicleID: vehicleID, moment: moment, category: type.expenseCategory, title: title, vendor: provider, amount: cost)
        : nil
    }
    return (document, expense)
  }
}

extension [ServicePlan] {
  /// The plan that a finished job completes. Names the owner typed match in any case.
  public func first(completedBy item: ServiceItem, named name: String) -> ServicePlan? {
    func plain(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    return first { !$0.isDeleted && $0.item == item && (item != .custom || plain($0.customName) == plain(name)) }
  }
}
