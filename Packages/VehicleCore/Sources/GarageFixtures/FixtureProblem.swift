#if DEBUG
import Foundation
import VehicleCore

/// Something in a fixture that the app would never have saved.
public struct FixtureProblem: Hashable, Sendable, CustomStringConvertible {
  public enum Kind: String, Sendable {
    case duplicateID, brokenLink, inTheFuture, beforeTheVehicle, odometerConflict, wrongAmount, wrongUnit, moreThanTheTank, endsBeforeItStarts
  }

  public let kind: Kind
  public let detail: String

  public var description: String { "\(kind.rawValue): \(detail)" }
}

extension Fixture {
  /// Checks links, dates, readings and amounts, with the app's own calculations where it has them.
  public func problems() -> [FixtureProblem] {
    var found: [FixtureProblem] = []
    func expect(_ isRight: Bool, _ kind: FixtureProblem.Kind, _ detail: @autoclosure () -> String) {
      if !isRight { found.append(FixtureProblem(kind: kind, detail: detail())) }
    }

    let vehicles = Dictionary(all(Vehicle.self).map { ($0.id, $0) }, uniquingKeysWith: { $1 })
    let expenses = Dictionary(all(Expense.self).map { ($0.id, $0) }, uniquingKeysWith: { $1 })
    let plans = Dictionary(all(ServicePlan.self).map { ($0.id, $0) }, uniquingKeysWith: { $1 })
    let payments = Dictionary(all(RecurringPayment.self).map { ($0.id, $0) }, uniquingKeysWith: { $1 })
    let categories = Set(all(CustomCategory.self).map(\.id))
    let now = options.now

    var seen: Set<UUID> = []
    for record in records { expect(seen.insert(record.id).inserted, .duplicateID, "\(record)") }

    func checkEntry(_ vehicleID: UUID, _ moment: Moment, _ name: String) {
      expect(moment.date <= now.date, .inTheFuture, "\(name) on \(moment.localDate)")
      guard let vehicle = vehicles[vehicleID] else { return expect(false, .brokenLink, "\(name) without its vehicle") }
      expect(moment.date >= vehicle.startedAt.date, .beforeTheVehicle, "\(name) on \(moment.localDate)")
    }
    func checkCategory(_ category: ExpenseCategory, _ name: String) {
      if case .custom(let id) = category { expect(categories.contains(id), .brokenLink, "\(name) without its category") }
    }

    for vehicle in vehicles.values { expect(vehicle.startedAt.date <= now.date, .inTheFuture, "\(vehicle.name) starts") }
    for reading: OdometerReading in all() { checkEntry(reading.vehicleID, reading.moment, "Reading") }
    for entry: EnergyEntry in all() {
      let name = "Fill of \(entry.quantity.value) \(entry.quantity.unit.rawValue) on \(entry.moment.localDate)"
      checkEntry(entry.vehicleID, entry.moment, name)
      expect(entry.quantity.unit.dimension == entry.source.dimension, .wrongUnit, name)
      expect(entry.quantity.value > 0 && entry.unitPrice > 0 && entry.total.minorUnits > 0, .wrongAmount, name)
      expect(entry.amountsAgree, .wrongAmount, "\(name) at \(entry.unitPrice) for \(entry.total.amount)")
      guard let vehicle = vehicles[entry.vehicleID] else { continue }
      expect(vehicle.energySources.contains(entry.source), .wrongUnit, "\(name): \(vehicle.name) does not take \(entry.source)")
      let tank = entry.source == vehicle.primaryEnergy ? vehicle.primaryCapacity : vehicle.secondaryCapacity
      if let tank { expect(entry.quantity.canonical <= tank.canonical, .moreThanTheTank, "\(name) in \(vehicle.name)") }
    }
    for expense in expenses.values {
      checkEntry(expense.vehicleID, expense.moment, "\(expense.category) \(expense.title)")
      checkCategory(expense.category, expense.title)
      expect(expense.amount.minorUnits > 0, .wrongAmount, "\(expense.category) \(expense.title)")
    }
    for item: ServiceRecordItem in all() {
      let service = expenses[item.expenseID]
      expect(service != nil, .brokenLink, "\(item.item) without its service")
      guard let planID = item.planID else { continue }
      expect(plans[planID] != nil && plans[planID]?.vehicleID == service?.vehicleID, .brokenLink, "\(item.item) without its plan")
      expect(plans[planID]?.item == item.item, .brokenLink, "\(item.item) completes another job")
    }
    for plan in plans.values {
      expect(vehicles[plan.vehicleID] != nil, .brokenLink, "Plan for \(plan.item) without its vehicle")
      expect(plan.startedOn <= now.localDate, .inTheFuture, "Plan for \(plan.item) starts")
    }
    for document: VehicleDocument in all() {
      expect(vehicles[document.vehicleID] != nil, .brokenLink, "\(document.type) without its vehicle")
      if let start = document.startsOn, let end = document.expiresOn { expect(start <= end, .endsBeforeItStarts, "\(document.type)") }
    }
    for payment in payments.values {
      if let vehicle = payment.vehicleID { expect(vehicles[vehicle] != nil, .brokenLink, "\(payment.payee) without a vehicle") }
      checkCategory(payment.category, payment.payee)
    }
    for record: PaymentRecord in all() {
      let name = "\(payments[record.recurringPaymentID]?.payee ?? "Payment"), \(record.period)"
      expect(payments[record.recurringPaymentID] != nil, .brokenLink, "\(name) without its payment")
      expect(payments[record.recurringPaymentID]?.rule.period(of: record.dueOn) == record.period, .brokenLink, "\(name) in another period")
      if let paidOn = record.paidOn { expect(paidOn <= now.localDate, .inTheFuture, name) }
      guard let expenseID = record.expenseID else { continue }
      expect(expenses[expenseID]?.amount == record.amount, .brokenLink, "\(name) without its expense")
    }

    let loans = Dictionary(all(Loan.self).map { ($0.id, $0) }, uniquingKeysWith: { $1 })
    for loan in loans.values {
      expect(vehicles[loan.vehicleID] != nil, .brokenLink, "Loan of \(loan.lender) without its vehicle")
      let report = LoanReport(loan, entries: all(), today: now.localDate)
      expect(report.isFinished || report.endsOn != nil, .wrongAmount, "Loan of \(loan.lender) never ends")
    }
    for entry: LoanEntry in all() {
      let loan = loans[entry.loanID]
      expect(loan != nil, .brokenLink, "\(entry.kind) without its loan")
      expect(entry.on <= now.localDate, .inTheFuture, "\(entry.kind) on \(entry.on)")
      expect(entry.amount.minorUnits > 0 && entry.amount.currency == loan?.currency, .wrongAmount, "\(entry.kind) on \(entry.on)")
    }

    for history in histories {
      for conflict in VehicleAnalysis(history).timeline.conflicts {
        found.append(
          FixtureProblem(
            kind: .odometerConflict,
            detail: "\(history.vehicle.name), \(conflict.earlier.reading.value) before \(conflict.later.reading.value) on \(conflict.later.moment.localDate)"))
      }
    }
    return found
  }
}

extension EnergyEntry {
  /// Whether the calculated field is what the fill-up form would have worked out from the two others.
  fileprivate var amountsAgree: Bool {
    guard let calculatedField else { return true }
    let values: [FillCalculator.Field: Decimal] = [.quantity: quantity.value, .unitPrice: unitPrice, .total: total.amount]
    var calculator = FillCalculator(currency: total.currency)
    for (field, value) in values where field != calculatedField { calculator.enter(value, for: field) }
    let result =
      switch calculatedField {
      case .quantity: calculator.quantity
      case .unitPrice: calculator.unitPrice
      case .total: calculator.total
      }
    return result == values[calculatedField]
  }
}
#endif
