import Foundation
import Testing
import VehicleCore
@testable import Features

@MainActor
struct LoanDraftTests {
  private let car = Example.car()
  private let format = Format(locale: Example.locale)

  private func draft(editing report: LoanReport? = nil, replacing payment: RecurringPayment? = nil) -> LoanDraft {
    LoanDraft(car, editing: report, replacing: payment, context: Example.context(), format: format)
  }

  private func filled() -> LoanDraft {
    let draft = draft()
    draft.principal = "8,00,000"
    draft.instalment = "16,607"
    draft.months = "60"
    draft.firstDue = CalendarDate("2025-03-05")!
    return draft
  }

  @Test func threeNumbersGiveTheRateAndWhatIsLeft() throws {
    let draft = filled()
    #expect(draft.isCalculated(.rate) && !draft.isCalculated(.instalment))
    #expect(draft.rate == "9")
    let preview = try #require(draft.preview)
    #expect(preview.paidCount == 22)  // March 2025 to December 2026.
    #expect(preview.endsOn == CalendarDate("2030-02-05"))
    #expect(preview.balance.minorUnits > 0 && preview.balance.minorUnits < 80_000_000)
  }

  @Test func theFieldTypedLastWins() throws {
    let draft = filled()
    draft.rate = "10.5"
    #expect(draft.isCalculated(.instalment) && !draft.isCalculated(.rate))
    let loan = try #require(draft.loan())
    #expect(loan.rate == Decimal(string: "10.5"))
    #expect(loan.instalment.amount > 16_607)
    #expect(loan.calculatedField == .instalment)
    draft.instalment = "17000"
    #expect(draft.isCalculated(.rate))
  }

  @Test func aFieldThatOnlyTakesTheFocusChangesNothing() {
    let draft = filled()
    draft.rate = draft.rate
    #expect(draft.isCalculated(.rate))
  }

  @Test func instalmentsThatDoNotCoverTheLoanAreExplained() {
    let draft = filled()
    draft.instalment = "1,000"
    #expect(draft.loan() == nil)
    #expect(draft.problem == "These EMIs add up to ₹60,000, which is less than the loan.")
  }

  @Test func nothingIsReadyWithoutTheThreeNumbers() {
    let draft = draft()
    #expect(draft.loan() == nil && draft.problem == nil && draft.rate.isEmpty)
    draft.principal = "800000"
    draft.months = "0"
    draft.instalment = "16607"
    #expect(draft.loan() == nil)
    draft.months = "12.5"
    #expect(draft.loan() == nil)
  }

  @Test func pastInstalmentsCountAsPaidHoweverItIsPaid() throws {
    let draft = filled()
    draft.isAutomatic = false
    let report = try #require(draft.preview)
    #expect(report.paidCount == 22)
    #expect(report.next?.dueOn == CalendarDate("2027-01-05"))
  }

  @Test func whatTheBankTookStaysPaidAfterChangingToByHand() throws {
    let saved = LoanReport(try #require(filled().loan()), entries: [], today: Example.today)
    let draft = draft(editing: saved)
    #expect(draft.principal == "800000" && draft.instalment == "16607" && draft.months == "60")
    draft.isAutomatic = false
    let report = try #require(draft.preview)
    #expect(report.id == saved.id && report.balance == saved.balance)
  }

  @Test func theLastDayOfTheMonthStays() throws {
    let draft = filled()
    draft.firstDue = CalendarDate("2025-02-28")!
    draft.isLastDay = true
    let loan = try #require(draft.loan())
    #expect(loan.anchorDay == 31)
    #expect(LoanReport(loan, entries: [], today: Example.today).lines[1].dueOn == CalendarDate("2025-03-31"))
    draft.firstDue = CalendarDate("2025-02-27")!
    #expect(!draft.isLastDay)
  }

  @Test func aPaymentThatBecomesALoanStops() throws {
    let payment = RecurringPayment(
      vehicleID: car.id, payee: "City Bank", category: .tax, amount: Money(16_607, "INR"),
      rule: RecurrenceRule(frequency: .monthly, start: CalendarDate("2025-03-05")!, anchorDay: 5))
    let draft = draft(replacing: payment)
    #expect(draft.lender == "City Bank" && draft.instalment == "16607")
    draft.principal = "800000"
    draft.months = "60"
    let records = try #require(draft.records())
    #expect((records[0] as? Loan)?.lender == "City Bank")
    #expect((records[1] as? RecurringPayment)?.isActive == false)
  }

  // MARK: Paying extra

  @Test func anExtraPaymentShowsWhatItSaves() throws {
    let report = try #require(filled().preview)
    let draft = ExtraDraft(report, format: format)
    #expect(draft.entry() == nil && draft.plan == nil)
    draft.amount = "50000"
    let plan = try #require(draft.plan)
    #expect(plan.saved.minorUnits > 0 && plan.instalmentsSaved >= 3)
    draft.fee = "abc"
    #expect(draft.entry() == nil)
    draft.fee = "500"
    #expect(draft.entry()?.fee == Money(500, "INR"))
  }

  @Test func moreThanIsLeftIsAPayoff() throws {
    let report = try #require(filled().preview)
    let draft = ExtraDraft(report, format: format)
    draft.amount = "800000"
    #expect(draft.isTooMuch && draft.entry() == nil)
    draft.isPayoff = true
    // The estimate is filled in, for the owner to correct.
    let entry = try #require(draft.entry())
    #expect(entry.kind == .payoff && abs(entry.amount.minorUnits - report.balance.minorUnits) < 100)
  }

  @Test func anEditedExtraIsComparedWithTheLoanWithoutIt() throws {
    let loan = try #require(filled().loan())
    let entry = LoanEntry(loanID: loan.id, kind: .extra, on: CalendarDate("2026-06-08")!, amount: Money(50_000, "INR"), fee: Money(800, "INR"))
    let report = LoanReport(loan, entries: [entry], today: Example.today)
    let draft = ExtraDraft(report, editing: entry, format: format)
    #expect(draft.amount == "50000" && draft.fee == "800")
    #expect(draft.report.entries.isEmpty)
    #expect(draft.entry()?.id == entry.id)
  }
}

@MainActor
struct LoanModelTests {
  private let car = Example.car()

  private func loan(isAutomatic: Bool, firstDue: String = "2026-10-20") -> Loan {
    let first = CalendarDate(firstDue)!
    return Loan(
      vehicleID: car.id, lender: "City Bank", principal: Money(120_000, "INR"), instalment: Money(10_494, "INR"), months: 12, rate: 9,
      firstDue: first, isAutomatic: isAutomatic, trackedFrom: isAutomatic ? first : CalendarDate("2026-12-01")!)
  }

  private var fills: [any VehicleRecord] {
    [
      car, Example.fill(car, "2026-11-01", km: 10_000, liters: 30), Example.fill(car, "2026-12-01", km: 10_500, liters: 25),
      Example.fill(car, "2026-12-20", km: 11_000, liters: 25),
    ]
  }

  @Test func anInstalmentNeverCountsAsACostOfDriving() async throws {
    let without = try await Example.model(fills)
    let with = try await Example.model(fills + [loan(isAutomatic: true)])
    let (a, b) = (try #require(without.current), try #require(with.current))
    #expect(b.loans.first?.paid.minorUnits ?? 0 > 0)
    #expect(a.analysis.runningCost() == b.analysis.runningCost())
    #expect(a.analysis.spend() == b.analysis.spend())
    #expect(a.monthSpend == b.monthSpend)
    #expect(a.log.count == b.log.count)
  }

  @Test func paidByHandMovesOnAndCanBeTakenBack() async throws {
    let model = try await Example.model([car, loan(isAutomatic: false)])
    let report = try #require(model.current?.currentLoan)
    let line = try #require(report.next)
    #expect(line.dueOn == CalendarDate("2026-12-20"))
    #expect(model.garage.due.first?.urgency == .overdue)
    let log = model.current?.log.count

    await model.pay(report, line)
    #expect(model.loan(report.id)?.next?.dueOn == CalendarDate("2027-01-20"))
    #expect(model.current?.log.count == log)
    #expect(model.notice?.text == "EMI marked as paid")

    await model.undo(try #require(model.notice))
    #expect(model.loan(report.id)?.next?.dueOn == CalendarDate("2026-12-20"))
    // The same month has the same ID, so paying again must bring it back.
    await model.pay(report, line)
    #expect(model.loan(report.id)?.next?.dueOn == CalendarDate("2027-01-20"))
  }

  @Test func theBankNeedsNoHelpSoItIsNotWhatIsNext() async throws {
    let model = try await Example.model([car, loan(isAutomatic: true)])
    #expect(model.garage.due.count == 1)
    #expect(model.garage.due.first?.happensByItself == true)
    #expect(model.current?.nextDue == nil)
  }

  @Test func aLoanStaysInTheGarageUntilEverythingIsDone() async throws {
    let loan = loan(isAutomatic: true)
    let payoff = LoanEntry(loanID: loan.id, kind: .payoff, on: Example.today, amount: Money(95_000, "INR"))
    let model = try await Example.model([car, loan, payoff])
    #expect(model.current?.currentLoan?.isFinished == true)
    #expect(model.garage.due.isEmpty)
    for step in LoanClosingStep.allCases { await model.toggle(step, of: try #require(model.loan(loan.id)).loan) }
    #expect(model.current?.currentLoan == nil)
    #expect(model.current?.loans.count == 1)
  }

  @Test func deletingALoanCanBeUndone() async throws {
    let model = try await Example.model([car, loan(isAutomatic: true)])
    let report = try #require(model.current?.loans.first)
    await model.delete([report.loan], notice: "Loan deleted")
    #expect(model.current?.loans.isEmpty == true && model.garage.due.isEmpty)
    await model.undo(try #require(model.notice))
    #expect(model.current?.loans.count == 1)
  }

  // MARK: Reminders and words

  private func requests(_ loan: Loan) async throws -> [ReminderRequest] {
    let model = try await Example.model([car, loan])
    return ReminderCenter.requests(model.garage, ReminderContents(payments: [], records: []), ReminderSettings(), Example.moment("2026-12-24"), model.format)
  }

  @Test func theBankIsAnnouncedThreeDaysBefore() async throws {
    let first = try #require(try await requests(loan(isAutomatic: true)).first)
    #expect(first.title == "City Bank: ₹10,494 leaves your account in 3 days")
    #expect(first.body == "Ruby · 20 January 2027")
    #expect(first.day == CalendarDate("2027-01-17") && first.action == .loan)
  }

  @Test func paidOnTheNotificationMarksThatMonth() async throws {
    let loan = loan(isAutomatic: false, firstDue: "2026-10-27")
    let request = try #require(try await requests(loan).first)
    #expect(request.title == "City Bank: ₹10,494 is due today")
    #expect(request.action == .payment && request.period == "2026-12")
    let model = try await Example.model([car, loan])
    let payload = ReminderPayload(request)
    await model.answer(payload, .paid)
    #expect(model.loan(loan.id)?.next?.dueOn == CalendarDate("2027-01-27"))
    // A second tap changes nothing.
    await model.answer(payload, .paid)
    #expect(model.loan(loan.id)?.next?.dueOn == CalendarDate("2027-01-27"))
  }

  @Test func eachRegionReadsItsOwnWords() {
    #expect(LoanWords(Locale(identifier: "en_IN")).left(38) == "38 EMIs left")
    #expect(LoanWords(Locale(identifier: "en_US")).left(1) == "1 payment left")
    #expect(LoanWords(Locale(identifier: "en_IN")).title(.letter).contains("NOC"))
    #expect(!LoanWords(Locale(identifier: "en_GB")).title(.letter).contains("NOC"))
    let format = Format(locale: Locale(identifier: "en_IN"))
    #expect(format.wholeMoney(Money(minorUnits: 54_321_078, currency: "INR")) == "₹5,43,211")
    #expect(format.rate(Decimal(string: "14.55")!) == "14.55%")
  }
}
