import Foundation
import Testing
@testable import VehicleCore

/// ₹8,00,000 at 9% for 60 months. The expected figures were worked out separately, month by month.
@Suite("Loans")
struct LoanTests {
  private let vehicleID = UUID()
  private func day(_ text: String) -> CalendarDate { CalendarDate(text)! }
  private func inr(_ amount: String) -> Money { Money(d(amount), "INR") }

  private func loan(
    _ principal: String = "800000", emi: String = "16606.68", months: Int = 60, rate: String = "9", from first: String = "2025-03-05",
    automatic: Bool = true, tracked: String? = nil
  ) -> Loan {
    Loan(
      vehicleID: vehicleID, lender: "Bank", principal: inr(principal), instalment: inr(emi), months: months, rate: d(rate),
      firstDue: day(first), isAutomatic: automatic, trackedFrom: day(tracked ?? first))
  }

  private func report(_ loan: Loan, _ entries: [LoanEntry] = [], today: String = "2026-12-25") -> LoanReport {
    LoanReport(loan, entries: entries, today: day(today))
  }

  private func extra(_ loan: Loan, _ amount: String, on date: String, effect: LoanEntry.Effect = .shorter, fee: String? = nil) -> LoanEntry {
    LoanEntry(loanID: loan.id, kind: .extra, on: day(date), amount: inr(amount), fee: fee.map(inr), effect: effect)
  }

  // MARK: The formula

  @Test func theInstalmentFollowsFromTheRate() {
    #expect(LoanMath.instalment(principal: 800_000, yearlyRate: 9, months: 60)?.rounded(2) == d("16606.68"))
    #expect(LoanMath.instalment(principal: 1_200, yearlyRate: 0, months: 12) == 100)
    #expect(LoanMath.instalment(principal: 0, yearlyRate: 9, months: 12) == nil)
    #expect(LoanMath.instalment(principal: 1_000, yearlyRate: 9, months: 0) == nil)
  }

  @Test func theRateFollowsFromTheInstalment() throws {
    let rate = try #require(LoanMath.yearlyRate(principal: 800_000, instalment: d("16606.68"), months: 60))
    #expect(abs(rate - 9) < d("0.001"))
    #expect(LoanMath.yearlyRate(principal: 1_200, instalment: 100, months: 12) == 0)
  }

  /// "Flat 8%" for three years: 1,00,000 + 24,000 interest over 36 months.
  @Test func aFlatRateIsReallyMuchHigher() throws {
    let rate = try #require(LoanMath.yearlyRate(principal: 100_000, instalment: d("3444.44"), months: 36))
    #expect(rate.rounded(1) == d("14.5"))
  }

  @Test func instalmentsThatDoNotAddUpToTheLoanHaveNoRate() {
    #expect(LoanMath.yearlyRate(principal: 1_200, instalment: 99, months: 12) == nil)
    #expect(LoanMath.yearlyRate(principal: 1_200, instalment: 0, months: 12) == nil)
  }

  // MARK: The dashboard

  @Test func twentyTwoPaidOfSixty() {
    let report = report(loan())
    #expect(report.paidCount == 22)
    #expect(report.openCount == 38)
    #expect(report.balance == inr("547324.53"))
    #expect(report.repaid == inr("252675.47"))
    #expect(report.interestPaid == inr("112671.49"))
    #expect(report.paid == inr("365346.96"))
    #expect(report.next?.dueOn == day("2027-01-05"))
    #expect(report.endsOn == day("2030-02-05"))
    #expect(!report.isFinished)
  }

  @Test func whatIsPaidIsAlwaysLoanPlusInterest() {
    let loan = loan()
    let entries = [
      extra(loan, "50000", on: "2026-02-10", fee: "500"),
      LoanEntry(loanID: loan.id, kind: .balance, on: day("2026-08-20"), amount: inr("500000")),
    ]
    let report = report(loan, entries)
    #expect(report.paid.minorUnits == report.repaid.minorUnits + report.interestPaid.minorUnits)
    #expect(report.fees == inr("500"))
  }

  /// Rounding leaves a few paise after 60 months. They belong to the last instalment and never make a 61st.
  @Test(arguments: ["16606.68", "16607", "16606", "16600"]) func roundingNeverAddsAMonth(emi: String) {
    let report = report(loan(emi: emi), today: "2025-03-01")
    #expect(report.lines.count == 60)
    #expect(report.lines.last?.balance.minorUnits == 0)
    #expect(report.lines.reduce(0) { $0 + $1.principal.minorUnits } == 80_000_000)
  }

  @Test func withoutInterestEveryInstalmentIsLoan() {
    let report = report(loan("1200", emi: "100", months: 12, rate: "0"), today: "2025-05-05")
    #expect(report.paidCount == 3)
    #expect(report.balance == inr("900"))
    #expect(report.interestPaid.minorUnits == 0)
  }

  @Test func currenciesWithoutDecimalsStayWhole() {
    var loan = loan()
    loan.principal = Money(2_000_000, "JPY")
    loan.instalment = Money(37_000, "JPY")
    loan.months = 60
    loan.rate = LoanMath.yearlyRate(principal: 2_000_000, instalment: 37_000, months: 60)!
    #expect(report(loan, today: "2025-03-01").lines.count == 60)
  }

  @Test func theThirtyFirstClampsAndComesBack() {
    var loan = loan(from: "2027-01-31")
    loan.anchorDay = 31
    let dates = report(loan, today: "2027-01-01").lines.prefix(4).map(\.dueOn.description)
    #expect(dates == ["2027-01-31", "2027-02-28", "2027-03-31", "2027-04-30"])
  }

  @Test func aLoanThatIsAllPaidIsFinished() {
    let report = report(loan(), today: "2030-02-05")
    #expect(report.isFinished)
    #expect(report.balance.minorUnits == 0)
    #expect(report.paidCount == 60)
    #expect(report.next == nil)
    #expect(report.finishedOn == day("2030-02-05"))
    // Years later nothing more is added.
    #expect(self.report(loan(), today: "2034-01-01").paid == report.paid)
  }

  @Test func aLoanThatHasNotStartedOwesEverything() {
    let report = report(loan(from: "2027-02-01"))
    #expect(report.balance == inr("800000"))
    #expect(report.paidCount == 0)
    #expect(report.progress == 0)
  }

  @Test func anInstalmentThatDoesNotCoverTheInterestNeverEnds() {
    let report = report(loan(emi: "5000"), today: "2025-03-01")
    #expect(report.endsOn == nil)
    #expect(report.next != nil)
  }

  // MARK: Paid by hand

  @Test func byHandOnlyWhatWasMarkedCounts() {
    let loan = loan(automatic: false, tracked: "2026-12-01")
    let open = report(loan)
    #expect(open.paidCount == 21)
    #expect(open.next?.dueOn == day("2026-12-05"))
    #expect(open.overdue.count == 1)
    let paid = report(loan, [loan.pay(open.next!, on: day("2026-12-25"))])
    #expect(paid.paidCount == 22)
    #expect(paid.overdue.isEmpty)
    #expect(paid.balance == inr("547324.53"))
  }

  @Test func payingTheSameMonthTwiceIsOneRecord() {
    let loan = loan(automatic: false)
    let line = report(loan).next!
    #expect(loan.pay(line, on: day("2026-12-25")).id == loan.pay(line, on: day("2026-12-26")).id)
  }

  // MARK: Extra payments

  @Test func payingExtraShortensTheLoan() throws {
    let loan = loan()
    let plan = try #require(report(loan).planning(extra: inr("50000")))
    #expect(plan.report.balance == inr("497324.53"))
    #expect(plan.instalmentsSaved == 4)
    #expect(plan.report.endsOn == day("2029-10-05"))
    #expect(abs(plan.saved.amount - 15_683) < 10)
    #expect(plan.report.instalment == loan.instalment)
  }

  @Test func payingExtraCanLowerTheInstalmentInstead() throws {
    let plan = try #require(report(loan()).planning(extra: inr("50000"), effect: .lower))
    #expect(plan.instalmentsSaved == 0)
    #expect(plan.report.openCount == 38)
    #expect(abs(plan.report.instalment.amount - d("15089.6")) < 1)
    #expect(plan.saved.minorUnits > 0)
  }

  @Test func theFeeComesOffTheSaving() throws {
    let report = report(loan())
    let free = try #require(report.planning(extra: inr("50000")))
    let charged = try #require(report.planning(extra: inr("50000"), fee: inr("20000")))
    #expect(charged.saved.minorUnits == free.saved.minorUnits - 2_000_000)
    #expect(charged.saved.minorUnits < 0)
  }

  @Test func moreThanWhatIsLeftIsNotAnExtraPayment() {
    #expect(report(loan()).planning(extra: inr("547324.53")) == nil)
    #expect(report(loan()).planning(extra: inr("0")) == nil)
  }

  @Test func suggestionsAreRoundAndPossible() {
    #expect(report(loan()).suggestedExtras == [inr("20000"), inr("50000"), inr("100000")])
    #expect(report(loan(), today: "2030-02-05").suggestedExtras.isEmpty)
  }

  @Test func anExtraPaymentCountsOnlyFromItsDay() {
    let loan = loan()
    let early = report(loan, [extra(loan, "50000", on: "2025-04-01")])
    let late = report(loan, [extra(loan, "50000", on: "2026-12-20")])
    #expect(early.balance.minorUnits < late.balance.minorUnits)
    #expect(early.repaid.minorUnits > late.repaid.minorUnits)
  }

  // MARK: The bank's figures

  @Test func theBankKnowsTheBalance() {
    let loan = loan()
    let report = report(loan, [LoanEntry(loanID: loan.id, kind: .balance, on: day("2026-12-20"), amount: inr("550100"))])
    #expect(report.balance == inr("550100"))
    #expect(report.repaid == inr("249900"))
    #expect(report.paid == inr("365346.96"))
  }

  /// The statement was from before this payment, whatever its due date.
  @Test func aLatePaymentStillLowersAMatchedBalance() {
    let loan = loan(automatic: false, tracked: "2026-12-01")
    let line = report(loan).next!
    let matched = LoanEntry(loanID: loan.id, kind: .balance, on: day("2026-12-20"), amount: inr("560000"))
    let paid = report(loan, [matched, loan.pay(line, on: day("2026-12-24"))])
    #expect(paid.balance == inr("547593.32"))
  }

  @Test func payingItOffEndsItWhateverTheEstimateSaid() {
    let loan = loan()
    let payoff = LoanEntry(loanID: loan.id, kind: .payoff, on: day("2026-12-20"), amount: inr("551000"), fee: inr("9000"))
    let report = report(loan, [payoff], today: "2027-06-01")
    #expect(report.isFinished)
    #expect(report.finishedOn == day("2026-12-20"))
    #expect(report.paidCount == 22)
    #expect(report.paid == inr("916346.96"))
    #expect(report.fees == inr("9000"))
    #expect(report.repaid == inr("800000"))
  }

  @Test func extraPaymentsPutTheLoanAheadOfItsPlan() {
    let loan = loan()
    #expect(report(loan).instalmentsAhead == 0)
    #expect(report(loan, [extra(loan, "50000", on: "2026-12-20")]).instalmentsAhead == 4)
  }

  @Test func halfwayIsLaterThanHalfOfTheTime() {
    let loan = loan()
    let start = report(loan, today: "2025-03-01")
    // The first years go mostly to interest, so half of the loan is left after month 34 and not 30.
    #expect(start.halfwayOn == start.lines.first { $0.balance.minorUnits <= 40_000_000 }?.dueOn)
    #expect((31...36).contains(start.lines.firstIndex { $0.dueOn == start.halfwayOn }.map { $0 + 1 } ?? 0))
    #expect(report(loan, today: "2029-01-01").halfwayOn == nil)
  }

  @Test func deletedEntriesDoNotCount() {
    let loan = loan()
    var gone = extra(loan, "50000", on: "2026-02-10")
    gone.stamp.deletedAt = Date(timeIntervalSince1970: 0)
    #expect(report(loan, [gone]).balance == report(loan).balance)
  }

  // MARK: The rest of the app

  @Test func instalmentsNeverTouchRunningCost() {
    let vehicle = Vehicle(name: "A", bodyType: .hatchback, paintHex: "#000000", primaryEnergy: .petrol, startingOdometer: .km(0), startedAt: Moment(date: Date(timeIntervalSince1970: 0), timeZoneID: "GMT"), currency: "INR")
    // The history a cost is worked out from has no place for a loan.
    let labels = Mirror(reflecting: VehicleHistory(vehicle: vehicle)).children.compactMap(\.label)
    #expect(!labels.contains { $0.lowercased().contains("loan") })
  }

  @Test func dueListsTheNextInstalment() throws {
    let vehicle = Vehicle(id: vehicleID, name: "A", bodyType: .hatchback, paintHex: "#000000", primaryEnergy: .petrol, startingOdometer: .km(0), startedAt: Moment(date: Date(timeIntervalSince1970: 0), timeZoneID: "GMT"), currency: "INR")
    let analyses = [VehicleAnalysis(VehicleHistory(vehicle: vehicle))]
    func due(_ loan: Loan, today: String = "2026-12-25") -> [DueItem] {
      DueItem.list(analyses, documents: [], payments: [], records: [], loans: [report(loan, today: today)], today: day(today))
    }
    let automatic = try #require(due(loan()).first)
    #expect(automatic.dueOn == day("2027-01-05"))
    #expect(automatic.urgency == .month)
    let late = try #require(due(loan(automatic: false, tracked: "2026-12-01")).first)
    #expect(late.urgency == .overdue)
    #expect(due(loan(), today: "2031-01-01").isEmpty)
    #expect(DueItem.list([], documents: [], payments: [], records: [], loans: [report(loan())], today: day("2026-12-25")).isEmpty)
  }

  @Test func remindersSuitHowItIsPaid() throws {
    let now = Moment(date: day("2026-12-25").start(in: .gmt), timeZoneID: "GMT")
    func plan(_ loan: Loan, _ settings: ReminderSettings = ReminderSettings()) -> [PlannedReminder] {
      ReminderPlanner.plan(due: [], payments: [], records: [], loans: [report(loan)], now: now, settings: settings)
    }
    // Before the bank takes it, there is still time to put money in the account.
    let bankLoan = loan()
    let automatic = try #require(plan(bankLoan).first)
    #expect(automatic.day == day("2027-01-02"))
    #expect(automatic.daysBefore == 3)
    let byHand = try #require(plan(loan(automatic: false, tracked: "2026-12-25")).first)
    #expect(byHand.day == day("2027-01-05"))
    #expect(plan(loan(), ReminderSettings(payments: false)).isEmpty)
    let topics = ReminderPlanner.openTopics(due: [], payments: [], records: [], loans: [report(bankLoan)], today: day("2026-12-25"))
    #expect(topics.contains(automatic.topic))
  }
}
