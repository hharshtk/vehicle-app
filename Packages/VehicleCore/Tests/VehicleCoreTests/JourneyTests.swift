import Foundation
import Testing
import VehicleCore

@Suite("Journey")
struct JourneyTests {
  /// Rows in short words, newest first, so a test reads like the screen.
  /// The months between them have their own tests.
  func rows(_ garage: Garage, _ filter: LogFilter = LogFilter()) -> [Journey.Row] {
    allRows(garage, filter).filter { if case .month = $0.content { false } else { true } }
  }

  func allRows(_ garage: Garage, _ filter: LogFilter = LogFilter()) -> [Journey.Row] {
    Journey(garage.analysis, filter: filter, timeZone: .gmt).rows
  }

  func months(_ garage: Garage, _ filter: LogFilter = LogFilter()) -> [Journey.Month] {
    allRows(garage, filter).compactMap { if case .month(let month) = $0.content { month } else { nil } }
  }

  func kinds(_ rows: [Journey.Row]) -> [String] {
    rows.map {
      switch $0.content {
      case .refill: "refill"
      case .leg: "leg"
      case .month: "month"
      case .event: "event"
      case .start: "start"
      }
    }
  }

  func legs(_ garage: Garage, _ filter: LogFilter = LogFilter()) -> [Journey.Leg] {
    rows(garage, filter).compactMap { if case .leg(let leg) = $0.content { leg } else { nil } }
  }

  // MARK: Between two refills

  @Test func aLegHasDistanceTimeMileageAndCost() throws {
    var garage = Garage()
    garage.fill("2026-01-05", 10_100, 40)
    garage.fill("2026-01-18", 10_550, 30)
    let leg = try #require(legs(garage).first)
    #expect(legs(garage).count == 1)
    #expect(leg.kilometers == 450)
    #expect(leg.days == 13)
    #expect(leg.gap == nil)
    let tank = try #require(leg.tank)
    #expect(tank.economy.value(in: .kmPerLiter) == 15)
    #expect(tank.refills == 1)
    #expect(tank.cost?.per(.kilometers).to(4) == d("6.6667"))
  }

  /// The brief's example: the partial fill gives no figure, and the next full tank gives one for both.
  @Test func aPartialFillIsCountedWithTheNextFullTank() throws {
    let legs = legs(.brief())
    #expect(legs.map(\.kilometers) == [250, 250, 450])
    #expect(legs[1].tank == nil)
    #expect(legs[1].gap == .partialFill)
    let tank = try #require(legs[0].tank)
    #expect(tank.refills == 2)
    #expect(tank.economy.kilometers == 500)
    #expect(tank.economy.quantity == 35)
    #expect(tank.cost?.total == Money(3_500, "INR"))
  }

  @Test func figuresMatchTheMileageReport() {
    let analysis = Garage.brief().analysis
    let shown = Journey(analysis, timeZone: .gmt).rows.compactMap { row -> Economy? in
      if case .leg(let leg) = row.content { leg.tank?.economy } else { nil }
    }
    #expect(shown.reversed() == analysis.mileage.segments.compactMap(\.economy))
  }

  @Test func nothingIsMeasuredBeforeTheFirstFullTank() {
    var garage = Garage()
    garage.fill("2026-01-05", 10_100, 10, full: false)
    garage.fill("2026-01-10", 10_300, 30)
    #expect(legs(garage).map(\.gap) == [.noFullTankBefore])
    #expect(legs(garage)[0].kilometers == 200)
    #expect(legs(garage)[0].tank == nil)
  }

  @Test func aMissedFillKeepsDistanceButNoMileage() {
    let legs = legs(.brief(missedLast: true))
    #expect(legs[0].kilometers == 250)
    #expect(legs[0].tank == nil)
    #expect(legs[0].gap == .missedFill)
    #expect(legs[2].tank != nil)
  }

  /// The missing fill is one leg back, and still spoils the tank that ends here.
  @Test func aMissedFillBeforeAPartialOneCountsForTheWholeTank() {
    var garage = Garage()
    garage.fill("2026-01-01", 10_000, 40)
    garage.fill("2026-01-10", 10_600, 10, full: false, missed: true)
    garage.fill("2026-01-20", 10_800, 30)
    #expect(legs(garage).map(\.gap) == [.missedFill, .missedFill])
    #expect(legs(garage).allSatisfy { $0.tank == nil })
  }

  // MARK: Odometer

  @Test func readingsInTheWrongOrderGiveNoFigures() {
    var garage = Garage()
    garage.fill("2026-01-05", 10_100, 30)
    garage.fill("2026-01-15", 90_000, 30)
    garage.fill("2026-01-25", 10_900, 30)
    garage.fill("2026-02-05", 11_300, 30)
    garage.fill("2026-02-15", 11_700, 30)
    let legs = legs(garage)
    // Either reading of the pair may be the wrong one, so every leg that touches them is left open.
    #expect(legs.map(\.gap) == [nil, .odometer, .odometer, .odometer])
    #expect(legs.map(\.kilometers) == [400, nil, nil, nil])
    #expect(legs[0].tank != nil)
    #expect(legs[0].tank?.comparison == nil, "A doubtful tank is nothing to compare with")
  }

  @Test func theSameReadingTwiceGivesNoDistance() {
    var garage = Garage()
    garage.fill("2026-01-05", 10_100, 30)
    garage.fill("2026-01-15", 10_100, 30)
    #expect(legs(garage).map(\.gap) == [.sameReading])
    #expect(legs(garage)[0].kilometers == nil)
  }

  @Test func aNewOdometerDoesNotBreakTheLeg() {
    var garage = Garage()
    garage.fill("2026-01-05", 10_100, 30)
    garage.replaceOdometer("2026-01-10", oldFinal: 10_300, newStart: 0)
    garage.fill("2026-01-15", 200, 25)
    #expect(legs(garage)[0].kilometers == 400)
    #expect(legs(garage)[0].tank?.economy.value(in: .kmPerLiter) == 16)
    #expect(kinds(rows(garage)) == ["refill", "leg", "event", "refill", "start"])
  }

  @Test func aLegKnowsBothReadings() {
    var garage = Garage()
    garage.fill("2026-01-05", 10_100, 30)
    garage.fill("2026-01-15", 10_550, 30)
    #expect(legs(garage)[0].odometer == Journey.Leg.Odometer(from: .km(10_100), to: .km(10_550)))
  }

  /// Also when they do not match, because then someone has to look at them.
  @Test func readingsThatDoNotMatchAreStillShown() {
    var garage = Garage()
    garage.fill("2026-01-05", 90_000, 30)
    garage.fill("2026-01-15", 10_550, 30)
    #expect(legs(garage)[0].odometer == Journey.Leg.Odometer(from: .km(90_000), to: .km(10_550)))
  }

  /// 10,100 to 200 would look like a mistake.
  @Test func aLegWithANewOdometerHasNoReadings() {
    var garage = Garage()
    garage.fill("2026-01-05", 10_100, 30)
    garage.replaceOdometer("2026-01-10", oldFinal: 10_300, newStart: 0)
    garage.fill("2026-01-15", 200, 25)
    #expect(legs(garage)[0].odometer == nil)
    #expect(legs(garage)[0].kilometers == 400)
  }

  // MARK: Months

  @Test func aMonthAddsUpWhatHappenedInIt() throws {
    var garage = Garage()
    garage.fill("2026-01-10", 10_100, 30)
    garage.fill("2026-01-20", 10_500, 20)
    garage.spend("2026-01-25", 500, .insurance)
    garage.spend("2026-01-26", 40, .parking, currency: "EUR")
    garage.fill("2026-02-10", 10_920, 30)
    let months = months(garage)
    #expect(months.map(\.start) == [day("2026-02-01"), day("2026-01-01")])
    #expect(months[1].fuel.all == [Money(5_000, "INR")])
    #expect(months[1].other.all == [Money(40, "EUR"), Money(500, "INR")])
    #expect(months[0].other.all.isEmpty)
    #expect(kinds(allRows(garage)) == ["month", "refill", "leg", "month", "event", "event", "refill", "leg", "refill", "start"])
  }

  /// The same estimate at the ends of a month as in Stats, so both screens say the same.
  @Test func theDistanceOfAMonthIsTheOneInStats() {
    var garage = Garage()
    garage.fill("2026-01-10", 10_100, 30)
    garage.fill("2026-02-10", 10_920, 30)
    let analysis = garage.analysis
    let report = StatsReport(analysis, period: .all, today: day("2026-02-20"), timeZone: .gmt)
    #expect(months(garage).reversed().map(\.kilometers) == report.months.map(\.kilometers))
  }

  @Test func aMonthWithADoubtfulReadingHasNoDistance() {
    var garage = Garage()
    garage.fill("2026-01-10", 10_100, 30)
    garage.fill("2026-02-10", 90_000, 30)
    garage.fill("2026-03-10", 10_900, 30)
    garage.fill("2026-04-10", 11_300, 30)
    garage.fill("2026-05-10", 11_700, 30)
    // January and April touch a wrong reading on the other side of their border.
    #expect(months(garage).map { $0.kilometers == nil } == [false, true, true, true, true])
    #expect(months(garage)[2].fuel["INR"] == Money(3_000, "INR"))
  }

  @Test func aMonthWithoutDrivingShowsNoDistance() {
    var garage = Garage()
    garage.spend("2026-01-10", 500, .insurance)
    #expect(months(garage)[0].kilometers == nil)
  }

  /// A sum over rows that are hidden would not match what is on screen.
  @Test func aFilterHidesTheMonths() {
    #expect(months(.brief(), LogFilter(kinds: [.energy])).isEmpty)
    #expect(months(.brief(), LogFilter(search: "x")).isEmpty)
  }

  @Test func theLineRunsPastAMonthButStartsBelowTheFirst() {
    var garage = Garage()
    garage.fill("2026-01-10", 10_100, 30)
    garage.fill("2026-02-10", 10_920, 30)
    let all = allRows(garage)
    #expect(kinds(all) == ["month", "refill", "leg", "month", "refill", "start"])
    #expect(all.map(\.above) == [nil, nil, .whole, .whole, .whole, .whole])
    #expect(all.map(\.below) == [nil, .whole, .whole, .whole, .whole, nil])
  }

  // MARK: Cost, fuels and vehicles

  @Test func aTankPaidInAnotherCurrencyHasNoCost() {
    var garage = Garage()
    garage.fill("2026-01-05", 10_100, 30)
    garage.fill("2026-01-15", 10_500, 25, currency: "EUR")
    #expect(legs(garage)[0].tank?.economy.value(in: .kmPerLiter) == 16)
    #expect(legs(garage)[0].tank?.cost == nil)
  }

  @Test func freeEnergyShowsNoCost() {
    var garage = Garage(energy: .electric)
    garage.fill("2026-01-05", 10_100, 30, unit: .kilowattHours, price: 0)
    garage.fill("2026-01-15", 10_280, 30, unit: .kilowattHours, price: 0)
    #expect(legs(garage)[0].tank?.economy.value(in: .kmPerKWh) == 6)
    #expect(legs(garage)[0].tank?.cost == nil)
  }

  @Test func twoFuelsShowDistanceOnly() {
    var garage = Garage(energy: .petrol, second: .cng)
    garage.fill("2026-01-05", 10_100, 30)
    garage.fill("2026-01-15", 10_300, 8, unit: .kilograms, source: .cng)
    #expect(legs(garage).map(\.gap) == [.twoFuels])
    #expect(legs(garage)[0].kilometers == 200)
    #expect(legs(garage)[0].tank == nil)
  }

  // MARK: Changes in mileage

  /// 15 km/L three times, then the given distance on 30 litres.
  func change(lastTank kilometers: Decimal) -> Journey.Comparison? {
    var garage = Garage()
    for (index, date) in ["2026-01-01", "2026-01-11", "2026-01-21", "2026-01-31"].enumerated() {
      garage.fill(date, 10_000 + Decimal(index) * 450, 30)
    }
    garage.fill("2026-02-10", 11_350 + kilometers, 30)
    return legs(garage)[0].tank?.comparison
  }

  @Test func aClearChangeIsMarked() {
    #expect(change(lastTank: 495)?.change == d("0.1"))
    #expect(change(lastTank: 495)?.tanks == 3)
    #expect(change(lastTank: 405)?.change == d("-0.1"))
  }

  @Test func aSmallChangeIsNot() {
    #expect(change(lastTank: 450) == nil)
    #expect(change(lastTank: 468) == nil)
    #expect(change(lastTank: 432) == nil)
  }

  /// Compared with the tanks before it, so an entry added later never changes what an old one says.
  @Test func laterTanksDoNotChangeEarlierOnes() {
    var garage = Garage()
    garage.fill("2026-01-01", 10_000, 30)
    garage.fill("2026-01-11", 10_450, 30)
    garage.fill("2026-01-21", 11_050, 30)
    let before = legs(garage)
    garage.fill("2026-01-31", 11_350, 30)
    #expect(Array(legs(garage).dropFirst()) == before)
    #expect(before.last?.tank?.comparison == nil, "The first tank has nothing before it")
    #expect(before.first?.tank?.comparison?.tanks == 1)
  }

  /// Total distance ÷ total fuel of the last five, never the mean of the figures.
  @Test func theBaselineIsWeightedAndRecent() throws {
    var garage = Garage()
    garage.fill("2026-01-01", 10_000, 30)
    garage.fill("2026-01-02", 10_100, 50)  // Long ago and very poor: no longer in the last five.
    var odometer: Decimal = 10_100
    for (index, tank) in [(300, 30), (600, 40), (300, 20), (300, 20), (500, 40)].enumerated() {
      odometer += Decimal(tank.0)
      garage.fill("2026-01-\(10 + index)", odometer, Decimal(tank.1))
    }
    garage.fill("2026-02-01", odometer + 640, 40)
    let comparison = try #require(legs(garage)[0].tank?.comparison)
    #expect(comparison.tanks == 5)
    #expect(comparison.change.to(4) == (Decimal(16) / (Decimal(2_000) / 150) - 1).to(4))
  }

  // MARK: Order and other entries

  @Test func otherEntriesSitBetweenTheRefillsWithoutChangingThem() {
    var garage = Garage()
    garage.fill("2026-01-05", 10_100, 30)
    garage.fill("2026-01-15", 10_550, 30)
    let plain = legs(garage)
    garage.spend("2026-01-08", 11_400, .insurance)
    garage.spend("2026-01-10", 6_850, .service, odometer: 10_300)
    garage.spend("2026-01-20", 60, .parking)
    #expect(legs(garage) == plain)
    #expect(kinds(rows(garage)) == ["event", "refill", "leg", "event", "event", "refill", "start"])
  }

  @Test func fillsAtTheSameMomentKeepTheOrderOfTheOdometer() {
    var garage = Garage()
    for odometer in [10_300, 10_100, 10_200] { garage.fill("2026-01-05", Decimal(odometer), 5) }
    let shown = rows(garage).compactMap { row -> Decimal? in if case .refill(let entry) = row.content { entry.odometer.value } else { nil } }
    #expect(shown == [10_300, 10_200, 10_100])
    #expect(legs(garage).map(\.kilometers) == [100, 100])
    #expect(legs(garage).map(\.days) == [0, 0])
  }

  @Test func theLineStartsWithTheVehicle() throws {
    var garage = Garage(odometer: 41_236)
    garage.fill("2026-01-05", 41_300, 30)
    let last = try #require(rows(garage).last)
    guard case .start(let odometer, _) = last.content else { Issue.record("No start"); return }
    #expect(odometer == .km(41_236))
    #expect(last.below == nil)
    #expect(rows(garage).first?.above == nil)
  }

  /// Someone types in an old bill later. The start would then sit in the middle of the line.
  @Test func olderEntriesReplaceTheStart() {
    var garage = Garage(start: "2026-01-10")
    garage.fill("2026-01-05", 9_800, 30)
    garage.fill("2026-01-20", 10_200, 30)
    #expect(kinds(rows(garage)) == ["refill", "leg", "refill"])
  }

  @Test func aVehicleWithoutEntriesHasNoJourney() { #expect(rows(Garage()).isEmpty) }

  @Test func deletedEntriesAreNotOnTheLine() {
    var garage = Garage.brief()
    garage.entries[1].stamp.deletedAt = noon("2026-02-01").date
    #expect(legs(garage).map(\.kilometers) == [250, 700])
  }

  // MARK: Filters

  @Test func aHiddenRefillNeverJoinsTheOnesAroundIt() {
    var garage = Garage()
    garage.fill("2026-01-05", 10_100, 30)
    garage.fill("2026-01-15", 10_500, 30)
    garage.fill("2026-01-25", 10_900, 30)
    garage.entries[0].station = "Hill Stop"
    garage.entries[2].station = "Hill Stop"
    let found = rows(garage, LogFilter(search: "hill"))
    #expect(kinds(found) == ["refill", "refill"])
    #expect(found[0].below == .broken)
    #expect(found[1].above == .broken)
  }

  @Test func filteringOtherEntriesKeepsTheLegs() {
    var garage = Garage()
    garage.fill("2026-01-05", 10_100, 30)
    garage.spend("2026-01-08", 11_400, .insurance)
    garage.fill("2026-01-15", 10_500, 30)
    let fuel = rows(garage, LogFilter(kinds: [.energy]))
    #expect(kinds(fuel) == ["refill", "leg", "refill"])
    #expect(fuel[1].above == .whole)
    #expect(kinds(rows(garage, LogFilter(kinds: [.expense(.insurance)]))) == ["event"])
    #expect(rows(garage, LogFilter(search: "nothing like this")).isEmpty)
  }

  @Test func theLineBreaksWhereSomethingIsMissing() {
    let all = rows(.brief(missedLast: true))
    #expect(kinds(all) == ["refill", "leg", "refill", "leg", "refill", "leg", "refill", "start"])
    #expect(all.map(\.below) == [.broken, .broken, .whole, .whole, .whole, .whole, .whole, nil])
    #expect(all.map(\.above) == [nil, .broken, .broken, .whole, .whole, .whole, .whole, .whole])
  }

  @Test func rowsHaveTheirOwnIDs() {
    let all = rows(.brief())
    #expect(Set(all.map(\.id)).count == all.count)
  }

  @Test func fiveHundredFillsAreQuick() {
    var garage = Garage(start: "2016-01-01", odometer: 0)
    let first = day("2016-01-02")
    for index in 0..<500 { garage.fill(first.adding(days: index * 7).description, Decimal(index * 420), 30, full: index % 4 != 3) }
    let analysis = garage.analysis
    let time = ContinuousClock().measure { #expect(Journey(analysis, timeZone: .gmt).rows.count > 1_000) }
    #expect(time < .milliseconds(500), "Took \(time)")
  }
}
