import Foundation
import Testing
import VehicleCore

@Suite("Recurring payments")
struct RecurrenceTests {
  @Test func the31stForAWholeYear() {
    let rule = RecurrenceRule(frequency: .monthly, start: day("2027-01-31"), anchorDay: 31)
    let days = rule.dueDates(from: day("2027-01-01"), through: day("2027-12-31")).map(\.day)
    #expect(days == [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
  }

  @Test func leapYear() {
    let rule = RecurrenceRule(frequency: .monthly, start: day("2028-01-31"), anchorDay: 31)
    #expect(rule.nextDueDate(onOrAfter: day("2028-02-01")) == day("2028-02-29"))
  }

  @Test func yearlyFrom29FebruaryReturnsToTheAnchorDay() {
    let rule = RecurrenceRule(frequency: .yearly, start: day("2028-02-29"), anchorDay: 29)
    let dates = rule.dueDates(from: day("2028-01-01"), through: day("2032-12-31"))
    #expect(dates.map(\.description) == ["2028-02-29", "2029-02-28", "2030-02-28", "2031-02-28", "2032-02-29"])
  }

  @Test func quarterlyAndWeekly() {
    let quarterly = RecurrenceRule(frequency: .quarterly, start: day("2026-11-30"), anchorDay: 30)
    #expect(
      quarterly.dueDates(from: day("2026-11-01"), through: day("2027-05-31")).map(\.description)
        == ["2026-11-30", "2027-02-28", "2027-05-30"])
    let weekly = RecurrenceRule(frequency: .weekly, start: day("2026-12-28"), anchorDay: 28)
    #expect(weekly.nextDueDate(onOrAfter: day("2026-12-29")) == day("2027-01-04"))
  }

  @Test func firstPaymentIsNeverBeforeTheStart() {
    let rule = RecurrenceRule(frequency: .monthly, start: day("2027-01-20"), anchorDay: 5)
    #expect(rule.nextDueDate(onOrAfter: day("2020-01-01")) == day("2027-02-05"))
  }

  @Test func sameperiodGivesTheSameRecordOnEveryPhone() {
    let payment = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
    let id = PaymentRecord.id(for: payment, period: "2027-02")
    #expect(id == UUID(uuidString: "17429c9c-23e6-5465-a0f8-3161e91959cf"))
    #expect(id != PaymentRecord.id(for: payment, period: "2027-03"))
    #expect(RecurrenceRule(frequency: .monthly, start: day("2027-01-31"), anchorDay: 31).period(of: day("2027-02-28")) == "2027-02")
    #expect(RecurrenceRule(frequency: .weekly, start: day("2027-01-04"), anchorDay: 4).period(of: day("2027-01-11")) == "2027-01-11")
  }

  @Test func derivedIDsMatchTheUUIDStandard() {
    let dns = UUID(uuidString: "6ba7b810-9dad-11d1-80b4-00c04fd430c8")!
    #expect(UUID(namespace: dns, name: "www.example.com") == UUID(uuidString: "2ed6657d-e927-568b-95e1-2665a8aea6a2"))
    let other = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
    #expect(
      UUID(namespace: other, name: String(repeating: "x", count: 200))
        == UUID(uuidString: "4b37aaf5-00c4-53d6-b1de-265991c4865e"))
  }
}

@Suite("Service plans")
struct ServiceTests {
  func plan(_ garage: Garage, distance: Distance? = nil, months: Int? = nil, on date: String = "2026-01-01", at km: Decimal = 10_000) -> ServicePlan {
    ServicePlan(
      vehicleID: garage.vehicle.id, item: .oil, everyDistance: distance, everyMonths: months,
      startedOn: day(date), startedAt: .km(km))
  }

  @Test func dateOnlyPlanIsNotAnEstimate() {
    let garage = Garage()
    let forecast = garage.analysis.forecast(for: plan(garage, months: 6), today: day("2026-02-01"))
    #expect(forecast.dueDate == day("2026-07-01"))
    #expect(forecast.trigger == .date)
    #expect(!forecast.isEstimated)
  }

  @Test func distanceWithoutARateHasNoDate() {
    let garage = Garage()
    let forecast = garage.analysis.forecast(for: plan(garage, distance: .km(5_000)), today: day("2026-02-01"))
    #expect(forecast.dueDate == nil)
    #expect(forecast.remainingKilometers == 5_000)
  }

  @Test func passingTheDistanceIsOverdueAndNotAnEstimate() {
    var garage = Garage()
    garage.read("2026-03-01", 15_100)
    let forecast = garage.analysis.forecast(for: plan(garage, distance: .km(5_000)), today: day("2026-03-05"))
    #expect(forecast.isOverdue)
    #expect(!forecast.isEstimated)
  }

  @Test func finishingAServiceMovesTheDueDateAndUndoingItMovesItBack() {
    var garage = Garage()
    let plan = plan(garage, months: 6)
    let service = garage.spend("2026-06-20", 4_000, odometer: 14_000)
    let item = ServiceRecordItem(expenseID: service, planID: plan.id, item: .oil)
    func due(_ items: [ServiceRecordItem]) -> CalendarDate? {
      VehicleAnalysis(
        VehicleHistory(vehicle: garage.vehicle, expenses: garage.expenses, serviceItems: items)
      ).forecast(for: plan, today: day("2026-06-21")).dueDate
    }
    #expect(due([]) == day("2026-07-01"))
    #expect(due([item]) == day("2026-12-20"))
    garage.expenses[0].stamp.deletedAt = Date(timeIntervalSince1970: 0)
    #expect(due([item]) == day("2026-07-01"))
  }

  @Test func odometerReplacementDoesNotResetAService() {
    var garage = Garage()
    garage.replaceOdometer("2026-01-10", oldFinal: 12_000, newStart: 0)
    garage.read("2026-01-31", 1_000)
    let forecast = garage.analysis.forecast(for: plan(garage, distance: .km(5_000)), today: day("2026-01-31"))
    #expect(forecast.remainingKilometers == 2_000)
    #expect(forecast.dueReading == .km(3_000))
  }

  @Test func monthsClampToShortMonths() {
    let garage = Garage(start: "2026-08-31")
    let forecast = garage.analysis.forecast(for: plan(garage, months: 6, on: "2026-08-31"), today: day("2026-09-01"))
    #expect(forecast.dueDate == day("2027-02-28"))
  }
}

@Suite("Calendar dates")
struct CalendarDateTests {
  @Test func rejectsDaysThatDoNotExist() {
    #expect(CalendarDate("2027-02-29") == nil)
    #expect(CalendarDate("2028-02-29") != nil)
    #expect(CalendarDate("2027-13-01") == nil)
    #expect(CalendarDate("hello") == nil)
  }

  @Test func addsDaysAcrossYearsAndLeapDays() {
    #expect(day("2026-11-30").adding(days: 40) == day("2027-01-09"))
    #expect(day("2028-02-28").adding(days: 1) == day("2028-02-29"))
    #expect(day("2027-01-01").days(since: day("2026-01-01")) == 365)
    #expect(day("2026-01-01").adding(days: -1) == day("2025-12-31"))
  }

  @Test func usesTheTimeZoneWhereItHappened() {
    // 20:00 UTC on 31 December is already 1 January in India.
    let instant = day("2026-12-31").start(in: TimeZone(identifier: "UTC")!).addingTimeInterval(20 * 3600)
    #expect(Moment(date: instant, timeZoneID: "Asia/Kolkata").localDate == day("2027-01-01"))
    #expect(Moment(date: instant, timeZoneID: "UTC").localDate == day("2026-12-31"))
  }
}
