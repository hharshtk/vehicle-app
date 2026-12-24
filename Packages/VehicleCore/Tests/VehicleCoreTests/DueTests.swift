import Foundation
import Testing
import VehicleCore

func cleaner(
  _ start: String = "2027-01-31", anchor: Int = 31, amount: Decimal = 500, every: PaymentFrequency = .monthly,
  vehicle: UUID? = nil, active: Bool = true
) -> RecurringPayment {
  RecurringPayment(
    vehicleID: vehicle, payee: "Ravi", category: .cleaning, amount: Money(amount, "INR"),
    rule: RecurrenceRule(frequency: every, start: day(start), anchorDay: anchor), isActive: active)
}

func settle(_ payment: RecurringPayment, _ period: PaymentPeriod, on date: String, as status: PaymentStatus = .paid) -> PaymentRecord {
  PaymentRecord(
    recurringPaymentID: payment.id, period: period.name, dueOn: period.dueOn, amount: period.amount,
    paidOn: status == .paid ? day(date) : nil, status: status)
}

@Suite("Recurring payments")
struct PaymentTests {
  /// The brief's test for milestone 3: a car cleaner paid on the 31st, for a whole year.
  @Test func theThirtyFirstForAWholeYear() throws {
    let payment = cleaner()
    var records: [PaymentRecord] = []
    var dates: [String] = []
    for _ in 1...12 {
      let period = try #require(payment.nextOpenPeriod(records))
      dates.append(period.dueOn.description)
      #expect(period.amount == Money(500, "INR"))
      records.append(settle(payment, period, on: period.dueOn.description))
    }
    #expect(dates == [
      "2027-01-31", "2027-02-28", "2027-03-31", "2027-04-30", "2027-05-31", "2027-06-30",
      "2027-07-31", "2027-08-31", "2027-09-30", "2027-10-31", "2027-11-30", "2027-12-31",
    ])
    #expect(Set(records.map(\.id)).count == 12)
    #expect(payment.nextOpenPeriod(records)?.dueOn == day("2028-01-31"))
  }

  @Test func payingLateDoesNotMoveTheNextDate() throws {
    let payment = cleaner()
    let january = try #require(payment.nextOpenPeriod([]))
    #expect(payment.nextOpenPeriod([settle(payment, january, on: "2027-02-20")])?.dueOn == day("2027-02-28"))
  }

  @Test func aSkippedMonthIsSettledToo() throws {
    let payment = cleaner()
    let january = try #require(payment.nextOpenPeriod([]))
    let skipped = settle(payment, january, on: "2027-01-31", as: .skipped)
    #expect(payment.nextOpenPeriod([skipped])?.name == "2027-02")
  }

  @Test func changingOneMonthLeavesTheOthersAlone() throws {
    let payment = cleaner()
    let changed = PaymentRecord(
      recurringPaymentID: payment.id, period: "2027-01", dueOn: day("2027-01-31"), amount: Money(350, "INR"))
    let periods = payment.openPeriods([changed], through: day("2027-02-28"))
    #expect(periods.map(\.amount) == [Money(350, "INR"), Money(500, "INR")])
  }

  @Test func theOldestUnpaidMonthComesFirst() {
    let payment = cleaner()
    let open = payment.openPeriods([], through: day("2027-03-31"))
    #expect(open.map(\.name) == ["2027-01", "2027-02", "2027-03"])
  }

  @Test func aStoppedPaymentAsksForNothing() {
    let payment = cleaner(active: false)
    #expect(payment.nextOpenPeriod([]) == nil)
    #expect(payment.openPeriods([], through: day("2028-01-01")).isEmpty)
  }

  @Test func anUndonePaymentIsOpenAgain() throws {
    let payment = cleaner()
    let january = try #require(payment.nextOpenPeriod([]))
    var record = settle(payment, january, on: "2027-01-31")
    record.stamp.deletedAt = noon("2027-02-01").date
    #expect(payment.nextOpenPeriod([record])?.name == "2027-01")
  }

  @Test func weeklyPeriodsAreNamedByTheirDate() {
    let payment = cleaner("2027-01-29", every: .weekly)
    #expect(payment.openPeriods([], through: day("2027-02-12")).map(\.name) == ["2027-01-29", "2027-02-05", "2027-02-12"])
  }
}

@Suite("Dust")
struct DustTests {
  let payment = cleaner("2027-01-10", anchor: 10)

  func dust(_ records: [PaymentRecord], _ today: String) -> Double {
    payment.progress(records, today: day(today))
  }

  @Test func buildsUpUntilTheNextWash() throws {
    let january = try #require(payment.nextOpenPeriod([]))
    let paid = [settle(payment, january, on: "2027-01-10")]
    #expect(dust(paid, "2027-01-10") == 0)
    #expect(abs(dust(paid, "2027-01-25") - 15.0 / 31) < 0.001)
    #expect(dust(paid, "2027-02-10") == 1)
    #expect(dust(paid, "2027-03-01") == 1)
  }

  @Test func washingEarlyStartsCleanFromThatDay() throws {
    let january = try #require(payment.nextOpenPeriod([]))
    let paid = [settle(payment, january, on: "2027-01-05")]
    #expect(dust(paid, "2027-01-05") == 0)
    #expect(dust(paid, "2027-01-20") > 0)
  }

  @Test func washingLateStartsCleanFromThatDay() throws {
    let january = try #require(payment.nextOpenPeriod([]))
    let paid = [settle(payment, january, on: "2027-01-20")]
    #expect(dust(paid, "2027-01-20") == 0)
    #expect(dust(paid, "2027-02-10") == 1)
  }

  @Test func aNewPaymentStartsDirtyOnlyWhenDue() {
    #expect(dust([], "2027-01-10") == 1)
    #expect(dust([], "2026-12-10") == 0)
  }
}

@Suite("Due list")
struct DueListTests {
  let today = day("2027-01-10")

  func items(
    _ garages: [Garage] = [], plans: [ServicePlan] = [], documents: [VehicleDocument] = [], payments: [RecurringPayment] = []
  ) -> [DueItem] {
    let analyses = garages.map { garage in
      VehicleAnalysis(
        VehicleHistory(
          vehicle: garage.vehicle, readings: garage.readings, energyEntries: garage.entries, expenses: garage.expenses,
          servicePlans: plans.filter { $0.vehicleID == garage.vehicle.id }))
    }
    return DueItem.list(analyses, documents: documents, payments: payments, records: [], today: today)
  }

  func insurance(_ vehicle: UUID, _ expires: String?) -> VehicleDocument {
    VehicleDocument(vehicleID: vehicle, type: .insurance, expiresOn: expires.map(day))
  }

  @Test(arguments: [
    ("2027-01-09", DueItem.Urgency.overdue), ("2027-01-10", .week), ("2027-01-17", .week), ("2027-01-18", .month),
    ("2027-02-09", .month), ("2027-02-10", .later),
  ])
  func urgency(_ date: String, _ expected: DueItem.Urgency) {
    let garage = Garage()
    let item = items([garage], documents: [insurance(garage.vehicle.id, date)]).first
    #expect(item?.urgency == expected)
    #expect(item?.daysLeft == day(date).days(since: today))
  }

  @Test func aDocumentWithoutAnEndIsNeverDue() {
    let garage = Garage()
    #expect(items([garage], documents: [insurance(garage.vehicle.id, nil)]).isEmpty)
  }

  @Test func sortedByUrgencyAcrossKinds() {
    var garage = Garage(start: "2026-10-20", odometer: 20_000)
    garage.read("2026-12-19", 21_800)
    let id = garage.vehicle.id
    // 30 km a day: due on 8 January by distance, two days ago.
    let oil = ServicePlan(
      vehicleID: id, item: .oil, everyDistance: .km(2_400), startedOn: day("2026-10-20"), startedAt: .km(20_000))
    let list = items(
      [garage], plans: [oil], documents: [insurance(id, "2027-06-01"), insurance(id, "2027-01-20")],
      payments: [cleaner("2027-01-12", anchor: 12, vehicle: id)])
    #expect(list.map(\.urgency) == [.overdue, .week, .month, .later])
    #expect(list.map(\.isEstimated) == [true, false, false, false])
  }

  @Test func aServiceWithoutADateStaysVisibleAtTheEnd() {
    let garage = Garage()
    let plan = ServicePlan(
      vehicleID: garage.vehicle.id, item: .oil, everyDistance: .km(5_000), startedOn: day("2026-01-01"), startedAt: .km(10_000))
    let list = items([garage], plans: [plan], documents: [insurance(garage.vehicle.id, "2030-01-01")])
    #expect(list.map(\.dueOn) == [day("2030-01-01"), nil])
    #expect(list.last?.urgency == .later)
  }

  @Test func anArchivedVehicleAsksForNothingButGeneralPaymentsStay() {
    let archived = UUID()
    let list = items(documents: [insurance(archived, "2027-01-12")], payments: [cleaner(vehicle: archived), cleaner()])
    #expect(list.count == 1)
    #expect(list.first?.vehicleID == nil)
  }

  @Test func serviceProgressUsesTheFurtherOfTimeAndDistance() {
    var garage = Garage(start: "2026-10-01", odometer: 20_000)
    garage.read("2026-11-30", 21_800)
    let plan = ServicePlan(
      vehicleID: garage.vehicle.id, item: .oil, everyDistance: .km(3_000), everyMonths: 12, startedOn: day("2026-10-01"),
      startedAt: .km(20_000))
    let forecast = garage.analysis.forecast(for: plan, today: day("2026-12-10"))
    #expect(abs(forecast.progress - 0.7) < 0.0001)  // 2,100 of 3,000 km
  }
}

@Suite("Reminders")
struct ReminderTests {
  func plan(
    _ due: [DueItem] = [], payments: [RecurringPayment] = [], records: [PaymentRecord] = [], now: String,
    hour: Double = 8, settings: ReminderSettings = ReminderSettings(), limit: Int = 50
  ) -> [PlannedReminder] {
    let time = Moment(date: day(now).start(in: .gmt).addingTimeInterval(hour * 3600), timeZoneID: "UTC")
    return ReminderPlanner.plan(due: due, payments: payments, records: records, now: time, settings: settings, limit: limit)
  }

  func document(_ expires: String, today: String, days: [Int] = [30, 7, 1]) -> [DueItem] {
    let garage = Garage()
    return DueItem.list(
      [garage.analysis],
      documents: [VehicleDocument(vehicleID: garage.vehicle.id, type: .insurance, expiresOn: day(expires), reminderDays: days)],
      payments: [], records: [], today: day(today))
  }

  @Test func documentsRemindThirtySevenAndOneDayBefore() {
    let reminders = plan(document("2027-03-01", today: "2027-01-10"), now: "2027-01-10")
    #expect(reminders.map(\.day) == [day("2027-01-30"), day("2027-02-22"), day("2027-02-28")])
  }

  @Test func daysThatHavePassedAreLeftOut() {
    #expect(plan(document("2027-03-01", today: "2027-02-10"), now: "2027-02-10").count == 2)
    #expect(plan(document("2027-03-01", today: "2027-04-10"), now: "2027-04-10").isEmpty)
  }

  @Test func todayCountsUntilNine() {
    let payment = cleaner("2027-01-10", anchor: 10)
    #expect(plan(payments: [payment], now: "2027-01-10", hour: 8).first?.day == day("2027-01-10"))
    #expect(plan(payments: [payment], now: "2027-01-10", hour: 9.5).first?.day == day("2027-02-10"))
  }

  @Test func servicesRemindFourteenAndThreeDaysBefore() {
    var garage = Garage(start: "2026-10-01", odometer: 20_000)
    garage.read("2026-11-30", 21_800)
    let oil = ServicePlan(
      vehicleID: garage.vehicle.id, item: .oil, everyDistance: .km(3_000), startedOn: day("2026-10-01"), startedAt: .km(20_000))
    let analysis = VehicleAnalysis(
      VehicleHistory(vehicle: garage.vehicle, readings: garage.readings, servicePlans: [oil]))
    let due = DueItem.list([analysis], documents: [], payments: [], records: [], today: day("2026-12-10"))
    #expect(plan(due, now: "2026-12-10").map(\.day) == [day("2026-12-26"), day("2027-01-06")])
  }

  @Test func settledPeriodsStayQuiet() throws {
    let payment = cleaner("2027-01-10", anchor: 10)
    let january = try #require(payment.nextOpenPeriod([]))
    let reminders = plan(payments: [payment], records: [settle(payment, january, on: "2027-01-09")], now: "2027-01-09")
    #expect(reminders.first?.day == day("2027-02-10"))
  }

  @Test func onlyTheNearestFiftyAreQueued() {
    let payments = (1...3).map { cleaner("2027-01-0\($0)", every: .weekly) }
    let reminders = plan(payments: payments, now: "2027-01-01")
    #expect(reminders.count == 50)
    #expect(reminders.map(\.day) == reminders.map(\.day).sorted())
    #expect(Set(reminders.map(\.id)).count == 50)
  }

  @Test func eachKindCanBeTurnedOff() {
    let due = document("2027-03-01", today: "2027-01-10")
    let payments = [cleaner("2027-01-20", anchor: 20)]
    let withoutDocuments = plan(due, payments: payments, now: "2027-01-10", settings: ReminderSettings(documents: false))
    #expect(!withoutDocuments.isEmpty)
    #expect(withoutDocuments.filter { !$0.isPayment }.isEmpty)
    #expect(plan(due, payments: payments, now: "2027-01-10", settings: ReminderSettings(payments: false)).count == 3)
  }
}

extension PlannedReminder {
  var isPayment: Bool { if case .payment = subject { true } else { false } }
}

/// A reminder that was put off until tomorrow must not come back once the matter is settled.
@Suite("Reminder topics")
struct ReminderTopicTests {
  private func open(_ due: [DueItem], _ payments: [RecurringPayment] = [], _ records: [PaymentRecord] = [], today: String) -> Set<String> {
    ReminderPlanner.openTopics(due: due, payments: payments, records: records, today: day(today))
  }

  private func due(_ garage: Garage, documents: [VehicleDocument] = [], today: String) -> [DueItem] {
    DueItem.list([garage.analysis], documents: documents, payments: [], records: [], today: day(today))
  }

  @Test func payingClosesOnlyThatPeriod() throws {
    let payment = cleaner("2027-01-10", anchor: 10)
    let reminders = ReminderPlanner.plan(due: [], payments: [payment], records: [], now: noon("2027-01-09"))
    let january = try #require(reminders.first).topic
    // February is due too, and nobody has paid January yet.
    #expect(open([], [payment], today: "2027-02-10").count == 2)
    #expect(open([], [payment], today: "2027-02-10").contains(january))

    let period = try #require(payment.nextOpenPeriod([]))
    let paid = payment.pay(period, at: noon("2027-02-10")).record
    #expect(!open([], [payment], [paid], today: "2027-02-10").contains(january))
    #expect(open([], [payment], [paid], today: "2027-02-10").count == 1)
  }

  @Test func aStoppedPaymentHasNothingOpen() {
    var payment = cleaner("2027-01-10", anchor: 10)
    payment.isActive = false
    #expect(open([], [payment], today: "2027-01-12").isEmpty)
  }

  @Test func renewingClosesTheOldEndDate() throws {
    let garage = Garage()
    let old = VehicleDocument(vehicleID: garage.vehicle.id, type: .insurance, expiresOn: day("2027-01-12"))
    let before = due(garage, documents: [old], today: "2027-01-05")
    let topic = try #require(ReminderPlanner.plan(due: before, payments: [], records: [], now: noon("2027-01-04")).first).topic
    #expect(open(before, today: "2027-01-05") == [topic])

    let renewed = old.renewed(until: day("2028-01-12"), cost: nil, title: "Insurance", at: noon("2027-01-05")).document
    #expect(!open(due(garage, documents: [renewed], today: "2027-01-05"), today: "2027-01-05").contains(topic))
  }

  @Test func aServiceStaysOpenWhileItsEstimateMoves() throws {
    var garage = Garage(start: "2026-10-01", odometer: 20_000)
    garage.read("2026-11-30", 21_800)
    let oil = ServicePlan(
      vehicleID: garage.vehicle.id, item: .oil, everyDistance: .km(3_000), startedOn: day("2026-10-01"), startedAt: .km(20_000))

    func list(_ readings: [OdometerReading], _ expenses: [Expense] = [], _ items: [ServiceRecordItem] = [], today: String) -> [DueItem] {
      let history = VehicleHistory(
        vehicle: garage.vehicle, readings: readings, expenses: expenses, serviceItems: items, servicePlans: [oil])
      return DueItem.list([VehicleAnalysis(history)], documents: [], payments: [], records: [], today: day(today))
    }
    let first = list(garage.readings, today: "2026-12-10")
    let topic = try #require(ReminderPlanner.plan(due: first, payments: [], records: [], now: noon("2026-12-10")).first).topic

    garage.read("2026-12-20", 22_500)
    let moved = list(garage.readings, today: "2026-12-21")
    #expect(moved.first?.dueOn != first.first?.dueOn)
    #expect(open(moved, today: "2026-12-21") == [topic])

    let service = Expense(
      vehicleID: garage.vehicle.id, moment: noon("2026-12-22"), category: .service, title: "", amount: Money(2_000, "INR"),
      odometer: .km(22_600))
    let done = list(
      garage.readings, [service], [ServiceRecordItem(expenseID: service.id, planID: oil.id, item: .oil)], today: "2026-12-22")
    #expect(!open(done, today: "2026-12-22").contains(topic))
  }
}
