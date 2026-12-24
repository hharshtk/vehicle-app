import Foundation
import Testing
import VehicleCore

@Suite("Stats")
struct StatsTests {
  /// Six fills, 500 km and 30 to 33 litres each, twenty days apart.
  func regular() -> Garage {
    var garage = Garage(start: "2026-06-30", odometer: 10_000)
    let dates = ["2026-07-01", "2026-07-21", "2026-08-10", "2026-08-30", "2026-09-19", "2026-10-09"]
    let liters: [Decimal] = [40, 32, 30, 33, 32, 30]
    for (index, date) in dates.enumerated() {
      garage.fill(date, 10_000 + Decimal(index) * 500, liters[index], price: 100 + Decimal(index))
    }
    return garage
  }

  func report(_ garage: Garage, _ period: StatsPeriod = .all, today: String = "2026-10-15") -> StatsReport {
    StatsReport(garage.analysis, period: period, today: day(today), timeZone: .gmt)
  }

  @Test(arguments: [(StatsPeriod.month, "2026-10-01"), (.quarter, "2026-08-01"), (.year, "2025-11-01")])
  func periodsCountWholeMonths(_ period: StatsPeriod, _ start: String) {
    let interval = period.interval(today: day("2026-10-15"), timeZone: .gmt)
    #expect(interval?.start == day(start).start(in: .gmt))
    #expect(interval?.end == day("2026-11-01").start(in: .gmt))
  }

  @Test func allTimeHasNoLimits() {
    #expect(StatsPeriod.all.interval(today: day("2026-10-15"), timeZone: .gmt) == nil)
  }

  @Test func theSlicesAddUpToTheTotal() {
    var garage = regular()
    garage.spend("2026-08-01", 5_000, .service)
    garage.spend("2026-08-02", 300, .parking)
    garage.spend("2026-08-03", 50, .parking, currency: "EUR")
    let report = report(garage)
    let total = report.slices.reduce(0) { $0 + $1.amount.minorUnits }
    #expect(total == report.spend["INR"].minorUnits)
    #expect(report.slices.map(\.kind) == [.energy, .expense(.service), .expense(.parking)])
    #expect(abs(report.slices.reduce(0) { $0 + $1.share } - 1) < 0.0001)
    #expect(report.excluded == [Money(50, "EUR")])
  }

  @Test func onlyThePeriodCounts() {
    let report = report(regular(), .quarter)
    #expect(report.tanks.count == 4)
    #expect(report.prices.count == 4)
    #expect(report.months.map(\.start) == [day("2026-08-01"), day("2026-09-01"), day("2026-10-01")])
  }

  @Test func monthlyDistancesAddUpToTheWholeDistance() {
    let report = report(regular())
    let sum = report.months.reduce(Decimal(0)) { $0 + $1.kilometers }
    #expect(sum.to(6) == 2_500)
    #expect(report.kilometers.to(6) == 2_500)
  }

  @Test func bestAndWorstComeFromThePeriod() {
    let report = report(regular(), .month)
    #expect(report.best?.quantity == 30)
    #expect(report.best == report.worst)
  }

  @Test func pricesUseTheVehiclesUnit() throws {
    var garage = Garage(distance: .miles, currency: "USD")
    garage.vehicle.volumeUnit = .usGallons
    garage.fill("2026-01-05", 10_100, 10, unit: .usGallons, price: 3)
    garage.fill("2026-01-15", 10_400, .init(string: "37.85411784")!, unit: .liters, price: 1)
    let prices = report(garage, today: "2026-01-20").prices.map(\.perUnit)
    #expect(prices.first == 3)
    #expect(prices.last?.to(6) == d("3.785412"))
  }

  // MARK: Findings

  @Test func lastTankAgainstTheUsual() throws {
    // 2,500 km on 157 litres is usual; the last tank did 500 km on 30.
    let finding = try #require(report(regular()).mileageFinding)
    guard case .lastTank(let change) = finding else { Issue.record("Wrong finding"); return }
    #expect(change.to(4) == d("0.0467"))
  }

  @Test func theMeaningDoesNotFlipForLitresPer100Km() throws {
    var garage = regular()
    garage.vehicle.economyUnit = .litersPer100Km
    guard case .lastTank(let change)? = report(garage).mileageFinding else { Issue.record("Wrong finding"); return }
    #expect(change > 0)
  }

  @Test func aSmallDifferenceIsUsual() {
    var garage = regular()
    garage.entries[5].quantity = Quantity(d("31.4"), .liters)
    #expect(report(garage).mileageFinding == .lastTankUsual)
  }

  @Test func biggestCategory() {
    var garage = regular()
    garage.spend("2026-08-01", 60_000, .service)
    guard case .topSpend(let kind, let share)? = report(garage).spendFinding else { Issue.record("Wrong finding"); return }
    #expect(kind == .expense(.service))
    #expect(share > 0.7)
  }

  @Test func priceChange() {
    guard case .price(let change)? = report(regular()).priceFinding else { Issue.record("Wrong finding"); return }
    #expect(change.to(4) == d("0.05"))  // 100 to 105
  }

  /// The month that is still running is not compared, because it is not over.
  @Test func distanceComparesTheLastTwoWholeMonths() {
    guard case .distance(let month, let change)? = report(regular()).distanceFinding else { Issue.record("Wrong finding"); return }
    #expect(month == day("2026-09-01"))
    #expect(change != 0)
  }

  @Test func energyShareOfTheRunningCost() {
    var garage = regular()
    garage.spend("2026-08-01", 16_126, .service)
    guard case .energyShare(let share)? = report(garage).costFinding else { Issue.record("Wrong finding"); return }
    #expect(share.to(2) == d("0.50"))
  }

  @Test func anEmptyVehicleHasNothingToSay() {
    let report = report(Garage())
    #expect(report.mileageFinding == nil)
    #expect(report.spendFinding == nil)
    #expect(report.priceFinding == nil)
    #expect(report.distanceFinding == nil)
    #expect(report.costFinding == nil)
    #expect(report.slices.isEmpty)
    #expect(report.kilometers == 0)
  }

  // MARK: Summary and recap

  @Test func spendThisMonthIncludesTheFirstFill() {
    var garage = Garage()
    garage.fill("2026-01-05", 10_100, 10)
    garage.spend("2026-01-31", 500)
    garage.spend("2026-02-01", 900)
    let january = day("2026-01-15").month(in: .gmt)
    #expect(garage.analysis.spend(in: january)["INR"] == Money(1_500, "INR"))
  }

  @Test func recapOfAMonth() throws {
    var garage = regular()
    garage.spend("2026-08-12", 9_000, .service)
    let recap = try #require(MonthlyRecap(garage.analysis, month: day("2026-08-20"), timeZone: .gmt))
    #expect(recap.start == day("2026-08-01"))
    #expect(recap.spend["INR"] == Money(3_060 + 3_399 + 9_000, "INR"))
    #expect(recap.bestTank?.quantity == 30)
    #expect(recap.biggestCost?.amount == Money(9_000, "INR"))
    #expect(recap.kilometers > 700)
  }

  @Test func aQuietMonthHasNoRecap() {
    #expect(MonthlyRecap(regular().analysis, month: day("2025-08-20"), timeZone: .gmt) == nil)
  }

  @Test func nextFillStartsFromTheLastOne() {
    var garage = regular()
    garage.entries[5].station = "Shell"
    let last = garage.analysis.lastEntry(of: .petrol)
    #expect(last?.station == "Shell")
    #expect(garage.analysis.lastEntry(of: .electric) == nil)
    #expect(garage.analysis.odometer?.value == 12_500)
  }

  @Test func theReadingBeforeABackDatedEntry() {
    let analysis = regular().analysis
    #expect(analysis.timeline.reading(before: noon("2026-08-15"))?.reading.value == 11_000)
    #expect(analysis.timeline.reading(before: noon("2026-06-01")) == nil)
  }
}
