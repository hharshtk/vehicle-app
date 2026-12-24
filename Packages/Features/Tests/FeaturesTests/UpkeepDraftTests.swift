import Foundation
import Testing
import VehicleCore
@testable import Features

@MainActor
struct ExpenseDraftTests {
  private let car = Example.car()

  private func oil(_ vehicle: Vehicle) -> ServicePlan {
    ServicePlan(vehicleID: vehicle.id, item: .oil, everyMonths: 12, startedOn: CalendarDate("2026-01-01")!, startedAt: .km(10_000))
  }

  private func draft(
    isService: Bool, plans: [ServicePlan] = [], completing plan: ServicePlan? = nil, editing item: LogItem? = nil
  ) async -> ExpenseDraft {
    let snapshot = await Example.snapshot(VehicleHistory(vehicle: car, servicePlans: plans))
    return ExpenseDraft(
      snapshot, isService: isService, completing: plan, editing: item, context: Example.context(), format: Format(locale: Example.locale))
  }

  @Test func aRepairNeedsAnAmount() async throws {
    let draft = await draft(isService: false)
    #expect(!draft.isReady)
    draft.amount = "1,250.50"
    draft.category = .repair
    draft.title = " Clutch cable "
    let expense = try #require(draft.records().first as? Expense)
    #expect(expense.amount == Money(minorUnits: 125_050, currency: "INR"))
    #expect(expense.category == .repair)
    #expect(expense.title == "Clutch cable")
    #expect(expense.odometer == nil)
  }

  @Test func aFreeServiceIsFineButMustSayWhatWasDone() async throws {
    let draft = await draft(isService: true)
    #expect(!draft.isReady)
    draft.toggle(try #require(draft.jobs.first { $0.item == .oil }))
    #expect(draft.isReady)
    draft.amount = "abc"
    #expect(!draft.isReady)
  }

  @Test func finishingAPlannedServiceStartsItsPlanAgain() async throws {
    let plan = oil(car)
    let draft = await draft(isService: true, plans: [plan], completing: plan)
    draft.toggle(try #require(draft.jobs.first { $0.item == .brakes }))
    #expect(draft.completedPlans.map(\.id) == [plan.id])
    let records = draft.records()
    let expense = try #require(records.first as? Expense)
    let items = records.compactMap { $0 as? ServiceRecordItem }
    #expect(items.map(\.item) == [.oil, .brakes])
    #expect(items.map(\.planID) == [plan.id, nil])
    #expect(items.allSatisfy { $0.expenseID == expense.id })
  }

  @Test func anExtraJobIsAddedOnce() async {
    let draft = await draft(isService: true)
    let count = draft.jobs.count
    draft.addJob(named: " Coolant ")
    draft.addJob(named: "Coolant")
    draft.addJob(named: "  ")
    #expect(draft.jobs.count == count + 1)
    #expect(draft.chosen.map(\.name) == ["Coolant"])
  }

  @Test func aJobThatIsTakenOffIsDeletedAndTheRestKeepTheirPlace() async throws {
    let expense = Expense(vehicleID: car.id, moment: Example.moment("2026-12-01"), category: .service, title: "", amount: Money(900, "INR"))
    let items = [ServiceRecordItem(expenseID: expense.id, item: .oil), ServiceRecordItem(expenseID: expense.id, item: .brakes)]
    let draft = await draft(isService: true, editing: .expense(expense, items))
    draft.toggle(try #require(draft.chosen.first { $0.item == .brakes }))
    let saved = draft.records()
    #expect((saved.first as? Expense)?.id == expense.id)
    let after = saved.compactMap { $0 as? ServiceRecordItem }
    #expect(after.first { $0.item == .oil }?.id == items[0].id)
    #expect(after.first { $0.item == .oil }?.isDeleted == false)
    #expect(after.first { $0.item == .brakes }?.isDeleted == true)
  }
}

@MainActor
struct DocumentDraftTests {
  private let car = Example.car()

  private func draft(editing document: VehicleDocument? = nil) -> DocumentDraft {
    DocumentDraft(car, editing: document, format: Format(locale: Example.locale))
  }

  @Test func needsSomethingWorthKeeping() {
    let draft = draft()
    #expect(!draft.isReady)
    draft.expiresOn = CalendarDate("2027-01-05")
    #expect(draft.isReady)
    draft.type = .other
    #expect(!draft.isReady)
    draft.title = "Roadside help"
    #expect(draft.isReady)
  }

  @Test func theDatesMustBeInOrder() {
    let draft = draft()
    draft.expiresOn = CalendarDate("2027-01-05")
    draft.startsOn = CalendarDate("2027-02-05")
    #expect(!draft.datesAreInOrder)
    #expect(draft.document() == nil)
  }

  @Test func editingKeepsTheDocument() throws {
    let old = VehicleDocument(
      vehicleID: car.id, type: .insurance, provider: "Safe Drive", number: "PN-1", expiresOn: CalendarDate("2027-01-05"),
      premium: Money(11_400, "INR"), reminderDays: [30, 7, 1])
    let draft = draft(editing: old)
    #expect(draft.premium == "11400")
    draft.reminderDays = [1, 60]
    let saved = try #require(draft.document())
    #expect(saved.id == old.id)
    #expect(saved.number == "PN-1")
    #expect(saved.premium == Money(11_400, "INR"))
    #expect(saved.reminderDays == [60, 1])
  }
}

@MainActor
struct PlanDraftTests {
  private func draft(_ vehicle: Vehicle, editing plan: ServicePlan? = nil) async -> PlanDraft {
    let snapshot = await Example.snapshot(VehicleHistory(vehicle: vehicle, servicePlans: plan.map { [$0] } ?? []))
    return PlanDraft(snapshot, editing: plan, context: Example.context(), format: Format(locale: Example.locale))
  }

  @Test func startsWithUsualFiguresForTheKindOfVehicle() async throws {
    let car = await draft(Example.car())
    #expect(car.everyDistance == "10000")
    #expect(car.everyMonths == 12)
    let plan = try #require(car.plan())
    #expect(plan.everyDistance == .km(10_000))
    #expect(plan.startedAt == .km(10_000))

    var scooter = Example.car()
    scooter.bodyType = .scooter
    #expect(await draft(scooter).everyDistance == "3000")
  }

  @Test func eitherADistanceOrATimeIsEnough() async {
    let draft = await draft(Example.car())
    draft.everyMonths = nil
    #expect(draft.isReady)
    draft.everyDistance = ""
    #expect(!draft.isReady)
    draft.everyMonths = 6
    #expect(draft.isReady)
    #expect(draft.plan()?.everyDistance == nil)
  }

  @Test func whatWasTypedSurvivesAnotherUnit() async throws {
    var car = Example.car()
    let old = ServicePlan(
      vehicleID: car.id, item: .oil, everyDistance: .km(10_000), everyMonths: 12, startedOn: CalendarDate("2026-06-17")!, startedAt: .km(46_300))
    car.distanceUnit = .miles
    let draft = await draft(car, editing: old)
    #expect(draft.everyDistance == "6213.7")
    let saved = try #require(draft.plan())
    #expect(saved.everyDistance == .km(10_000))
    #expect(saved.startedAt == .km(46_300))
  }
}

@MainActor
struct PaymentDraftTests {
  private func draft(editing payment: RecurringPayment? = nil) -> PaymentDraft {
    PaymentDraft(Example.car(), editing: payment, context: Example.context(), format: Format(locale: Example.locale))
  }

  @Test func needsAPayeeAndAnAmount() throws {
    let draft = draft()
    #expect(!draft.isReady)
    draft.payee = " Ravi "
    draft.amount = "600"
    let payment = try #require(draft.payment())
    #expect(payment.payee == "Ravi")
    #expect(payment.amount == Money(600, "INR"))
    #expect(payment.rule.frequency == .monthly)
  }

  @Test func theThirtyFirstShowsHowShortMonthsAreHandled() {
    let draft = draft()
    draft.firstDue = CalendarDate("2026-12-31")!
    #expect(draft.laterDates == ["2027-01-31", "2027-02-28", "2027-03-31"].map { CalendarDate($0)! })
  }

  @Test func theThirtiethCanMeanTheLastDay() throws {
    let draft = draft()
    draft.payee = "Ravi"
    draft.amount = "600"
    draft.firstDue = CalendarDate("2026-11-30")!
    #expect(draft.canBeLastDay)
    #expect(draft.laterDates.first == CalendarDate("2026-12-30"))
    draft.isLastDay = true
    #expect(draft.laterDates.first == CalendarDate("2026-12-31"))
    #expect(try #require(draft.payment()).rule.anchorDay == 31)

    draft.firstDue = CalendarDate("2026-12-30")!
    #expect(!draft.canBeLastDay)
    #expect(!draft.isLastDay)
  }

  @Test func editingAnotherFieldKeepsTheLastDay() throws {
    let old = RecurringPayment(
      payee: "Ravi", category: .cleaning, amount: Money(600, "INR"),
      rule: RecurrenceRule(frequency: .monthly, start: CalendarDate("2026-11-30")!, anchorDay: 31))
    let draft = draft(editing: old)
    #expect(draft.isLastDay)
    draft.amount = "650"
    let saved = try #require(draft.payment())
    #expect(saved.id == old.id)
    #expect(saved.rule == old.rule)
    #expect(saved.vehicleID == nil)
  }
}
