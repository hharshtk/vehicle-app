import Foundation
import Testing
import VehicleCore

@Suite("Mileage")
struct MileageTests {
  @Test func noEntriesAsksForTwoFullFills() {
    let analysis = Garage().analysis
    #expect(analysis.mileage.availability == .needsFullFills(2))
    #expect(analysis.mileage.average == nil)
    #expect(analysis.mileage.fuelCost == nil)
    #expect(analysis.runningCost() == nil)
  }

  @Test func oneFullFillAsksForOneMore() {
    var garage = Garage()
    garage.fill("2026-01-01", 10_000, 40)
    #expect(garage.analysis.mileage.availability == .needsFullFills(1))
    #expect(garage.analysis.mileage.average == nil)
  }

  @Test func partialFillsBeforeTheFirstFullFillAreIgnored() {
    var garage = Garage()
    garage.fill("2026-01-01", 10_000, 10, full: false)
    garage.fill("2026-01-03", 10_100, 10, full: false)
    #expect(garage.analysis.mileage.availability == .needsFullFills(2))
    garage.fill("2026-01-05", 10_200, 30)
    garage.fill("2026-01-10", 10_650, 30)
    #expect(garage.analysis.mileage.segments.count == 1)
    #expect(garage.analysis.mileage.average?.value(in: .kmPerLiter)?.to(2) == 15)
  }

  @Test func missedFillThatIsPartialCancelsItsSegmentOnly() {
    var garage = Garage()
    garage.fill("2026-01-01", 10_000, 40)
    garage.fill("2026-01-05", 10_300, 10, full: false, missed: true)
    garage.fill("2026-01-10", 10_600, 20)
    garage.fill("2026-01-20", 11_000, 25)
    let mileage = garage.analysis.mileage
    #expect(mileage.segments.map(\.isValid) == [false, true])
    #expect(mileage.average?.value(in: .kmPerLiter) == 16)
  }

  @Test func onlyMissedSegmentsStillAsksForOneMore() {
    var garage = Garage()
    garage.fill("2026-01-01", 10_000, 40)
    garage.fill("2026-01-10", 10_450, 30, missed: true)
    #expect(garage.analysis.mileage.availability == .needsFullFills(1))
  }

  @Test func deletingAMiddleFillRecalculatesWhatFollows() {
    var garage = Garage.brief()
    garage.entries.removeAll { $0.odometer == .km(10_450) }
    let mileage = garage.analysis.mileage
    #expect(mileage.segments.count == 1)
    #expect(mileage.average?.kilometers == 950)
    #expect(mileage.average?.quantity == 35)
  }

  @Test func deletedEntriesAreIgnored() {
    var garage = Garage.brief()
    let index = garage.entries.firstIndex { $0.odometer == .km(10_700) }!
    garage.entries[index].stamp.deletedAt = Date(timeIntervalSince1970: 0)
    #expect(garage.analysis.mileage.latest?.quantity == 20)
  }

  @Test func backdatedFillSplitsTheSegmentItLandsIn() {
    var garage = Garage()
    garage.fill("2026-01-01", 10_000, 40)
    garage.fill("2026-01-20", 10_900, 30)
    #expect(garage.analysis.mileage.segments.count == 1)
    garage.fill("2026-01-10", 10_450, 30)  // Added last, dated in the middle.
    let segments = garage.analysis.mileage.segments
    #expect(segments.map(\.kilometers) == [450, 450])
    #expect(segments.map(\.quantity) == [30, 30])
  }

  @Test func twoFillsOnOneDayAreOrderedByOdometer() {
    var garage = Garage()
    garage.fill("2026-01-02", 10_500, 25)
    garage.fill("2026-01-02", 10_100, 40)
    #expect(garage.analysis.mileage.latest?.kilometers == 400)
  }

  @Test func twoFullFillsAtTheSameOdometerGiveNoFigure() {
    var garage = Garage()
    garage.fill("2026-01-01", 10_000, 40)
    garage.fill("2026-01-02", 10_000, 2)
    #expect(garage.analysis.mileage.segments.first?.status == .invalid(.noDistance))
    #expect(garage.analysis.mileage.average == nil)
  }

  @Test func fallingOdometerGivesNoFigure() {
    var garage = Garage()
    garage.fill("2026-01-05", 10_500, 40)
    garage.fill("2026-01-10", 10_200, 30)
    #expect(garage.analysis.mileage.segments.first?.status == .invalid(.odometerConflict))
  }

  @Test func odometerReplacedInsideASegment() {
    var garage = Garage()
    garage.fill("2026-01-01", 10_000, 40)
    garage.replaceOdometer("2026-01-05", oldFinal: 10_200, newStart: 0)
    garage.fill("2026-01-10", 250, 30)
    #expect(garage.analysis.mileage.latest?.kilometers == 450)
    #expect(garage.analysis.mileage.average?.value(in: .kmPerLiter) == 15)
  }

  @Test func twoEnergySourcesShowCostAndNotMileage() throws {
    var garage = Garage(second: .cng)
    garage.fill("2026-01-01", 10_000, 30)
    garage.fill("2026-01-02", 10_050, 8, unit: .kilograms, price: 80, source: .cng)
    garage.fill("2026-01-10", 10_300, 8, unit: .kilograms, price: 80, source: .cng)
    garage.fill("2026-01-20", 10_500, 5)
    let analysis = garage.analysis
    #expect(analysis.mileage.availability == .notSeparable)
    #expect(analysis.mileage.average == nil)
    #expect(analysis.mileage.segments.isEmpty)
    // The first fill of each source is left out: (640 + 500) ÷ 500 km.
    #expect(analysis.energyCost()?.per(.kilometers) == d("2.28"))
  }

  @Test func bestTankIsTheOneThatWentFurthestPerLitre() {
    let mileage = Garage.brief().analysis.mileage
    #expect(mileage.best?.economy?.value(in: .kmPerLiter)?.to(2) == 15)
    #expect(mileage.worst?.economy?.value(in: .kmPerLiter)?.to(2) == d("14.29"))
  }

  @Test func improvementIsPositiveWhateverTheUnit() throws {
    let better = Economy(kilometers: 450, quantity: 30, dimension: .volume)
    let worse = Economy(kilometers: 500, quantity: 35, dimension: .volume)
    #expect(better.improvement(over: worse).to(2) == d("0.05"))
    #expect(EconomyUnit.litersPer100Km.lowerIsBetter)
    #expect(!EconomyUnit.mpgUS.lowerIsBetter)
    let betterFigure = try #require(better.value(in: .litersPer100Km))
    let worseFigure = try #require(worse.value(in: .litersPer100Km))
    #expect(betterFigure < worseFigure)
  }

  @Test func economyHasNoValueInTheWrongDimension() {
    #expect(Economy(kilometers: 1, quantity: 1, dimension: .energy).value(in: .kmPerLiter) == nil)
  }

  @Test func foreignFillIsLeftOutOfFuelCostButKeptInMileage() throws {
    var garage = Garage()
    garage.fill("2026-01-01", 10_000, 40)
    garage.fill("2026-01-10", 10_400, 25)
    garage.fill("2026-01-20", 10_900, 25, price: 2, currency: "EUR")
    let mileage = garage.analysis.mileage
    let cost = try #require(mileage.fuelCost)
    #expect(cost.per(.kilometers) == d("6.25"))
    #expect(cost.excluded == [Money(50, "EUR")])
    #expect(mileage.average?.value(in: .kmPerLiter) == 18)
  }
}

@Suite("Running cost")
struct RunningCostTests {
  @Test func januaryAndFebruaryShareTheDriveBetweenThem() throws {
    // 1 Jan to 2 Mar is 60 days and 600 km, so every day is 10 km.
    var garage = Garage(start: "2026-01-01")
    garage.read("2026-03-02", 10_600)
    garage.spend("2026-02-10", 560)
    let zone = TimeZone(identifier: "UTC")!
    let february = DateInterval(start: day("2026-02-01").start(in: zone), end: day("2026-03-01").start(in: zone))
    let cost = try #require(garage.analysis.runningCost(in: february))
    #expect(cost.kilometers.to(6) == 280)
    #expect(cost.per(.kilometers).to(6) == 2)
  }

  @Test func neverProjectsPastTheLastReading() {
    var garage = Garage(start: "2026-01-01")
    garage.read("2026-01-11", 10_100)
    let zone = TimeZone(identifier: "UTC")!
    let later = DateInterval(start: day("2026-02-01").start(in: zone), end: day("2026-03-01").start(in: zone))
    #expect(garage.analysis.runningCost(in: later) == nil)
  }

  @Test func otherCurrenciesAreReportedAndNeverAdded() throws {
    var garage = Garage()
    garage.read("2026-01-11", 10_100)
    garage.spend("2026-01-05", 500)
    garage.spend("2026-01-06", 84, .parking, currency: "EUR")
    let cost = try #require(garage.analysis.runningCost())
    #expect(cost.per(.kilometers) == 5)
    #expect(cost.excluded == [Money(84, "EUR")])
  }

  @Test func costPerMile() throws {
    var garage = Garage(odometer: 0, distance: .miles, currency: "USD")
    garage.read("2026-01-11", 100)
    garage.spend("2026-01-05", 25)
    #expect(garage.analysis.runningCost()?.per(.miles).to(6) == d("0.25"))
  }
}
