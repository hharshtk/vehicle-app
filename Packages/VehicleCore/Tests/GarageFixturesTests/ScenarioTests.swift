import Foundation
import GarageFixtures
import Testing
import VehicleCore

private func moment(_ day: String, hour: Double = 12, zone: String = "Asia/Kolkata") -> Moment {
  Moment(date: CalendarDate(day)!.start(in: TimeZone(identifier: zone)!).addingTimeInterval(hour * 3600), timeZoneID: zone)
}

private func options(_ now: Moment = moment("2026-12-24"), region: String = "en_IN", seed: UInt64 = FixtureOptions.defaultSeed) -> FixtureOptions {
  FixtureOptions(now: now, region: RegionDefaults(locale: Locale(identifier: region)), seed: seed)
}

/// Every record as text, so two fixtures can be compared in full.
private func text(_ fixture: Fixture) throws -> [String] {
  let encoder = JSONEncoder()
  encoder.outputFormatting = .sortedKeys
  return try fixture.records.map { String(decoding: try encoder.encode($0), as: UTF8.self) }
}

/// These run for every scenario in the list, so a new one is checked without a new test.
@Suite("Every scenario")
struct EveryScenarioTests {
  /// Days that are hard on calendars: short months, a leap day, clock changes, the first of January, and a phone opened at night.
  static let days = [
    moment("2026-12-24"), moment("2028-02-29", hour: 0.2), moment("2027-03-31", hour: 23.9, zone: "Europe/Berlin"),
    moment("2027-01-01", hour: 6, zone: "America/New_York"), moment("2026-10-25", hour: 1.5, zone: "Europe/London"),
  ]

  @Test(arguments: FixtureScenario.all, days)
  func itsRecordsFitTogether(_ scenario: FixtureScenario, _ now: Moment) {
    for region in ["en_IN", "en_US", "de_DE", "en_GB"] {
      for seed in [FixtureOptions.defaultSeed, 1, 987_654_321] {
        // Many seeds matter less for the biggest one, and it takes longest.
        if scenario.id == "large" && (region != "en_IN" || seed == 1) { continue }
        let problems = scenario.make(options(now, region: region, seed: seed)).problems()
        let kinds = Set(problems.map(\.kind))
        #expect(kinds == scenario.expectedProblems, "\(region), seed \(seed): \(problems.prefix(5))")
      }
    }
  }

  @Test(arguments: FixtureScenario.all.filter { $0.id != "large" })
  func anySeedWorks(_ scenario: FixtureScenario) {
    for seed in UInt64(100)..<150 {
      let problems = scenario.make(options(seed: seed)).problems()
      #expect(Set(problems.map(\.kind)) == scenario.expectedProblems, "Seed \(seed): \(problems.prefix(5))")
    }
  }

  @Test(arguments: FixtureScenario.all)
  func theSameOptionsGiveTheSameRecords(_ scenario: FixtureScenario) throws {
    let first = try text(scenario.make(options()))
    #expect(try text(scenario.make(options())) == first)
    guard scenario.id != "empty" else { return }
    // Another seed is another set of vehicles, so both fit into one garage.
    let other = scenario.make(options(seed: 12))
    #expect(Set(other.records.map(\.id)).isDisjoint(with: scenario.make(options()).records.map(\.id)))
  }

  /// A day later, the same scenario is the same story one day later.
  @Test(arguments: FixtureScenario.all)
  func datesCountFromToday(_ scenario: FixtureScenario) {
    let (today, tomorrow) = (scenario.make(options()), scenario.make(options(moment("2026-12-25"))))
    #expect(today.records.count == tomorrow.records.count || scenario.id == "history")  // Its birthdays move with the month.
    #expect(tomorrow.all(EnergyEntry.self).last?.moment.localDate == today.all(EnergyEntry.self).last?.moment.localDate.adding(days: 1) || scenario.id == "history")
  }

  @Test func theirNamesAreUnique() {
    #expect(Set(FixtureScenario.all.map(\.id)).count == FixtureScenario.all.count)
    #expect(FixtureScenario.named("overdue")?.title == "Everything overdue")
    #expect(FixtureScenario.named("no such scenario") == nil)
  }
}

/// That each scenario shows what its name says, on any day of the year.
@Suite("What a scenario is for")
struct ScenarioPurposeTests {
  static let days = (0..<24).map { moment("2027-01-31", hour: 7).adding(days: $0 * 16) }

  @Test func newUsers() {
    #expect(FixtureScenario.empty.make(options()).records.isEmpty)
    #expect(FixtureScenario.new.make(options()).records.count == 1)
    let one = FixtureScenario.one.make(options()).histories.map(VehicleAnalysis.init)
    #expect(one.map(\.mileage.availability) == [.needsFullFills(1)])
  }

  @Test(arguments: days)
  func onlyTheRightOnesAreOverdue(_ now: Moment) {
    #expect(FixtureScenario.regular.make(options(now)).due.filter { $0.urgency == .overdue }.isEmpty)
    let ahead = FixtureScenario.upcoming.make(options(now)).due
    #expect(ahead.count == 9)
    #expect(ahead.allSatisfy { $0.urgency == .week || $0.urgency == .month }, "\(ahead.map { ($0.dueOn?.description ?? "?", $0.urgency) })")
    let late = FixtureScenario.overdue.make(options(now)).due
    #expect(late.count == 6)
    #expect(late.allSatisfy { $0.urgency == .overdue }, "\(late.map { ($0.dueOn?.description ?? "?", $0.urgency) })")
  }

  @Test(arguments: days)
  func upkeepIsAtEveryStage(_ now: Moment) {
    let plans = FixtureScenario.maintenance.make(options(now)).due
    #expect(plans.count == 7)
    #expect(Set(plans.map(\.urgency)) == [.overdue, .month, .later])
    #expect(plans.contains { $0.isEstimated })
    let papers = FixtureScenario.insurance.make(options(now))
    #expect(Set(papers.all(VehicleDocument.self).map(\.type)) == Set(DocumentType.allCases))
    #expect(Set(papers.due.map(\.urgency)) == Set(DueItem.Urgency.allCases))
  }

  @Test func theFamilyHasEverything() {
    let fleet = FixtureScenario.fleet.make(options())
    let vehicles = fleet.all(Vehicle.self)
    #expect(Set(vehicles.map(\.bodyType)) == Set(BodyType.allCases))
    #expect(Set(vehicles.flatMap(\.energySources)) == Set(EnergySource.allCases))
    #expect(vehicles.count { $0.archivedAt != nil } == 1)
    #expect(Set(fleet.all(Expense.self).map(\.amount.currency) + fleet.all(EnergyEntry.self).map(\.total.currency)) == ["INR", "EUR"])
    #expect(Set(fleet.all(EnergyEntry.self).map(\.source)) == Set(EnergySource.allCases))
  }

  @Test func eightYearsHaveAReplacedOdometer() throws {
    let analysis = VehicleAnalysis(try #require(FixtureScenario.history.make(options()).histories.first))
    #expect(analysis.timeline.points.contains { $0.source == .replacement })
    // The dashboard started again, and the distance did not.
    #expect(analysis.kilometers(in: nil) > 80_000)
    #expect(try #require(analysis.odometer).kilometers < 60_000)
    #expect(analysis.mileage.segments.contains { $0.status == .invalid(.missedFill) })
  }

  @Test func partialFillsStillGiveAMileage() {
    let fixture = FixtureScenario.partial.make(options())
    let fills = fixture.all(EnergyEntry.self)
    #expect(fills.count { !$0.isFull } > fills.count / 2)
    #expect(fills.contains { $0.calculatedField == .quantity })
    for history in fixture.histories { #expect(VehicleAnalysis(history).mileage.availability == .ready) }
  }

  @Test func gapsCannotAllBeMeasured() {
    let analyses = FixtureScenario.gaps.make(options()).histories.map(VehicleAnalysis.init)
    let reasons = Set(analyses.flatMap(\.mileage.segments).map(\.status))
    #expect(reasons.isSuperset(of: [.valid, .invalid(.missedFill), .invalid(.odometerConflict)]))
    #expect(Set(analyses.map(\.mileage.availability)).isSuperset(of: [.notSeparable, .needsFullFills(2)]))
  }

  @Test func theSpeedTestHasTheSizeOfTheQualityBar() {
    let large = FixtureScenario.large.make(options())
    #expect(large.all(Vehicle.self).count == 10)
    let entries = large.all(EnergyEntry.self).count + large.all(Expense.self).count
    #expect((4_800...5_400).contains(entries), "\(entries)")
  }
}

/// The check has to find what is wrong, or a green test says nothing.
@Suite("Fixture problems")
struct FixtureProblemTests {
  @Test func mistakesAreFound() {
    let scenario = FixtureScenario(id: "wrong", title: "", summary: "") { garage in
      let car = garage.vehicle("Wrong", .sedan, paint: "#1F3F8F", .petrol, odometer: 500, since: -10, tank: 40)
      garage.fill(car, -5, odometer: 700, Quantity(41, .liters))
      garage.fill(car, -4, odometer: 600, Quantity(5, .kilowattHours))
      garage.expense(car, -20, .tolls, "", "", 100)
      garage.expense(car, -1, .custom(UUID()), "", "", 100) { $0.amount = Money(0, "INR") }
      garage.document(car, .insurance, from: garage.today, until: garage.today.adding(days: -1))
      garage.expense(car, -2, .parking, "", "", 100) { $0.vehicleID = UUID() }
      garage.expense(car, -2, .parking, "", "", 100) { $0.moment.date += 7 * 86_400 }
    }
    let found = Set(scenario.make(options()).problems().map(\.kind))
    #expect(
      found == [
        .moreThanTheTank, .wrongUnit, .odometerConflict, .beforeTheVehicle, .brokenLink, .wrongAmount, .endsBeforeItStarts, .inTheFuture,
      ])
  }
}

extension Moment {
  fileprivate func adding(days: Int) -> Moment { Moment(date: date.addingTimeInterval(Double(days) * 86_400), timeZoneID: timeZoneID) }
}

extension FixtureScenario: CustomTestStringConvertible {
  public var testDescription: String { id }
}
