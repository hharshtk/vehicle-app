import Foundation
import Testing
@testable import VehicleCore

/// Paying, skipping and renewing from the Due list.
struct SettleTests {
  private let vehicleID = UUID()

  private func cleaner(vehicle: UUID?) -> RecurringPayment {
    RecurringPayment(
      vehicleID: vehicle, payee: "Ravi", purpose: "Car cleaning", category: .cleaning, amount: Money(500, "INR"),
      rule: RecurrenceRule(frequency: .monthly, start: day("2027-01-31"), anchorDay: 31))
  }

  /// The brief's check for the car cleaner, through the same calls the screens make.
  @Test func payingEveryMonthForAYear() throws {
    let payment = cleaner(vehicle: vehicleID)
    var records: [PaymentRecord] = []
    var paid: [String] = []
    for _ in 1...12 {
      let period = try #require(payment.nextOpenPeriod(records))
      let settled = payment.pay(period, at: noon(period.dueOn.description))
      let expense = try #require(settled.expense)
      #expect(expense.amount == Money(500, "INR"))
      #expect(expense.moment.localDate == period.dueOn)
      #expect(settled.record.expenseID == expense.id)
      records.append(settled.record)
      paid.append(period.dueOn.description)
    }
    #expect(
      paid == [
        "2027-01-31", "2027-02-28", "2027-03-31", "2027-04-30", "2027-05-31", "2027-06-30", "2027-07-31", "2027-08-31",
        "2027-09-30", "2027-10-31", "2027-11-30", "2027-12-31",
      ])
    #expect(payment.nextOpenPeriod(records)?.dueOn == day("2028-01-31"))
  }

  @Test func theExpenseSaysWhatWasPaidAndToWhom() throws {
    let payment = cleaner(vehicle: vehicleID)
    let period = try #require(payment.nextOpenPeriod([]))
    let expense = try #require(payment.pay(period, amount: Money(350, "INR"), at: noon("2027-02-02")).expense)
    #expect(expense.vehicleID == vehicleID)
    #expect(expense.category == .cleaning)
    #expect(expense.title == "Car cleaning")
    #expect(expense.vendor == "Ravi")
    #expect(expense.amount == Money(350, "INR"))
  }

  @Test func aPaymentWithoutAVehicleKeepsOnlyItsOwnRecord() throws {
    let payment = cleaner(vehicle: nil)
    let period = try #require(payment.nextOpenPeriod([]))
    let settled = payment.pay(period, at: noon("2027-01-31"))
    #expect(settled.expense == nil)
    #expect(settled.record.status == .paid)
    #expect(settled.record.paidOn == day("2027-01-31"))
    #expect(payment.nextOpenPeriod([settled.record])?.dueOn == day("2027-02-28"))
  }

  @Test func skippingMovesOnWithoutSpending() throws {
    let payment = cleaner(vehicle: vehicleID)
    let period = try #require(payment.nextOpenPeriod([]))
    let skipped = payment.skip(period)
    #expect(skipped.status == .skipped && skipped.expenseID == nil && skipped.paidOn == nil)
    #expect(payment.nextOpenPeriod([skipped])?.dueOn == day("2027-02-28"))
  }

  @Test func anotherAmountIsForThatMonthOnly() throws {
    let payment = cleaner(vehicle: vehicleID)
    let period = try #require(payment.nextOpenPeriod([]))
    let changed = payment.change(period, to: Money(650, "INR"))
    let open = try #require(payment.nextOpenPeriod([changed]))
    #expect(open.dueOn == day("2027-01-31") && open.amount == Money(650, "INR"))
    let paid = payment.pay(open, at: noon("2027-01-31"))
    #expect(paid.record.id == changed.id)
    #expect(payment.nextOpenPeriod([paid.record])?.amount == Money(500, "INR"))
  }

  // MARK: Documents

  @Test func aRenewalStartsFromTheOldEnd() {
    let insurance = VehicleDocument(vehicleID: vehicleID, type: .insurance, expiresOn: day("2027-01-05"))
    #expect(insurance.nextExpiry(today: day("2026-12-24")) == day("2028-01-05"))
    #expect(insurance.nextExpiry(today: day("2027-02-10")) == day("2028-01-05"))
    // Long forgotten: whole years are added until the date is ahead again.
    #expect(insurance.nextExpiry(today: day("2029-06-01")) == day("2030-01-05"))
  }

  @Test func aLeapDayRenewalClamps() {
    let document = VehicleDocument(vehicleID: vehicleID, type: .inspection, expiresOn: day("2028-02-29"))
    #expect(document.nextExpiry(today: day("2028-02-20")) == day("2029-02-28"))
  }

  @Test func renewingCreatesTheExpense() throws {
    let insurance = VehicleDocument(
      vehicleID: vehicleID, type: .insurance, provider: "Safe Drive", startsOn: day("2026-01-05"), expiresOn: day("2027-01-05"),
      premium: Money(9_000, "INR"))
    let renewed = insurance.renewed(until: day("2028-01-05"), cost: Money(9_500, "INR"), title: "Insurance", at: noon("2026-12-28"))
    #expect(renewed.document.id == insurance.id)
    #expect(renewed.document.startsOn == day("2027-01-05"))
    #expect(renewed.document.expiresOn == day("2028-01-05"))
    #expect(renewed.document.premium == Money(9_500, "INR"))
    let expense = try #require(renewed.expense)
    #expect(expense.category == .insurance)
    #expect(expense.vendor == "Safe Drive")
    #expect(expense.amount == Money(9_500, "INR"))
  }

  @Test func aFreeRenewalCostsNothing() {
    let document = VehicleDocument(vehicleID: vehicleID, type: .inspection, expiresOn: day("2027-01-05"))
    let renewed = document.renewed(until: day("2028-01-05"), cost: nil, title: "MOT", at: noon("2027-01-07"))
    #expect(renewed.expense == nil)
    #expect(renewed.document.startsOn == day("2027-01-07"))
    #expect(document.type.expenseCategory == .tax)
  }

  // MARK: Services

  @Test func aServiceCompletesTheMatchingPlans() {
    let oil = ServicePlan(vehicleID: vehicleID, item: .oil, everyMonths: 12, startedOn: day("2026-01-01"), startedAt: .km(0))
    let coolant = ServicePlan(
      vehicleID: vehicleID, item: .custom, customName: "Coolant", everyMonths: 24, startedOn: day("2026-01-01"), startedAt: .km(0))
    let plans = [oil, coolant]
    #expect(plans.first(completedBy: .oil, named: "")?.id == oil.id)
    #expect(plans.first(completedBy: .custom, named: "coolant ")?.id == coolant.id)
    #expect(plans.first(completedBy: .custom, named: "Wipers") == nil)
    #expect(plans.first(completedBy: .tyres, named: "") == nil)
  }
}

/// Stopping a payment and starting it again later.
struct ResumeTests {
  @Test func theMonthsInBetweenAreNotOwed() throws {
    var payment = RecurringPayment(
      payee: "Ravi", category: .cleaning, amount: Money(500, "INR"),
      rule: RecurrenceRule(frequency: .monthly, start: day("2027-01-31"), anchorDay: 31), isActive: false)
    #expect(payment.nextOpenPeriod([]) == nil)
    payment = payment.resumed(on: day("2027-06-10"))
    #expect(payment.isActive)
    #expect(payment.nextOpenPeriod([])?.dueOn == day("2027-06-30"))
    #expect(payment.rule.anchorDay == 31)
  }

  @Test func aQuarterlyPaymentKeepsItsMonths() throws {
    let payment = RecurringPayment(
      payee: "Garage rent", category: .parking, amount: Money(500, "INR"),
      rule: RecurrenceRule(frequency: .quarterly, start: day("2027-01-15"), anchorDay: 15), isActive: false)
    #expect(payment.resumed(on: day("2027-06-10")).nextOpenPeriod([])?.dueOn == day("2027-07-15"))
  }
}
