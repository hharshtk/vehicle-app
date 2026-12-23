import Foundation
import Testing
import VehicleCore

@Suite("Odometer")
struct OdometerTests {
  @Test func readingsComeFromEverySource() {
    var garage = Garage()
    garage.fill("2026-01-05", 10_200, 20)
    garage.spend("2026-01-07", 500, odometer: 10_250)
    garage.spend("2026-01-08", 50, .parking)  // No odometer, so no reading.
    garage.read("2026-01-10", 10_400)
    let timeline = garage.analysis.timeline
    #expect(timeline.points.map(\.source) == [.start, .energy, .expense, .manual])
    #expect(timeline.points.last?.reading == .km(10_400))
    #expect(timeline.conflicts.isEmpty)
  }

  @Test func fallingReadingIsReportedWithBothSides() throws {
    var garage = Garage()
    garage.read("2026-01-05", 10_500)
    garage.read("2026-01-10", 10_050)
    let conflict = try #require(garage.analysis.timeline.conflicts.first)
    #expect(conflict.earlier.reading == .km(10_500))
    #expect(conflict.later.reading == .km(10_050))
  }

  @Test func checksANewReadingAgainstItsNeighbours() {
    var garage = Garage()
    garage.read("2026-01-10", 10_500)
    let timeline = garage.analysis.timeline
    #expect(timeline.check(.km(10_600), at: noon("2026-01-20")) == nil)
    #expect(timeline.check(.km(10_500), at: noon("2026-01-20")) == nil)
    #expect(timeline.check(.km(10_400), at: noon("2026-01-20"))?.isLowerThanEarlier == true)
    #expect(timeline.check(.km(10_900), at: noon("2026-01-05"))?.isLowerThanEarlier == false)
  }

  @Test func editingAReadingDoesNotCompareItWithItself() {
    var garage = Garage()
    garage.read("2026-01-10", 10_500)
    let id = garage.readings[0].id
    #expect(garage.analysis.timeline.check(.km(10_200), at: noon("2026-01-10"), replacing: id) == nil)
  }

  @Test func replacementKeepsDistanceContinuous() {
    var garage = Garage()
    garage.replaceOdometer("2026-01-10", oldFinal: 10_800, newStart: 5)
    garage.read("2026-01-20", 205)
    let timeline = garage.analysis.timeline
    #expect(timeline.conflicts.isEmpty)
    #expect(timeline.points.last?.kilometers == 11_000)
    #expect(timeline.check(.km(300), at: noon("2026-01-25")) == nil)
    #expect(timeline.check(.km(100), at: noon("2026-01-25")) != nil)
  }

  @Test func typedMilesAreNeverChanged() {
    let reading = Distance(6_214, .miles)
    #expect(reading.value(in: .miles) == 6_214)
    #expect(reading.kilometers == d("10000.463616"))
  }
}

@Suite("Daily distance")
struct DailyDistanceTests {
  @Test func needsReadingsFourteenDaysApart() {
    var garage = Garage(start: "2026-01-01", expectedMonthly: 912)
    garage.read("2026-01-14", 10_390)
    #expect(garage.analysis.dailyDistance(today: day("2026-01-14"))?.basis == .expected)
    #expect(garage.analysis.dailyDistance(today: day("2026-01-14"))?.kilometersPerDay == 30)
    garage.read("2026-01-15", 10_420)
    #expect(garage.analysis.dailyDistance(today: day("2026-01-15"))?.basis == .measured)
    #expect(garage.analysis.dailyDistance(today: day("2026-01-15"))?.kilometersPerDay == 30)
  }

  @Test func ignoresReadingsOlderThanNinetyDays() {
    var garage = Garage(start: "2025-01-01", expectedMonthly: 304)
    garage.read("2025-06-01", 15_000)
    #expect(garage.analysis.dailyDistance(today: day("2026-01-15"))?.kilometersPerDay == 10)
  }

  @Test func isUnknownWithoutReadingsOrAnExpectation() {
    #expect(Garage().analysis.dailyDistance(today: day("2026-01-15")) == nil)
  }

  @Test func clockChangesDoNotMoveDays() {
    // New York moves its clocks on 8 March 2026.
    let zone = "America/New_York"
    var garage = Garage(start: "2026-03-01")
    garage.vehicle.startedAt = noon("2026-03-01", zone: zone)
    garage.readings.append(
      OdometerReading(
        vehicleID: garage.vehicle.id, moment: noon("2026-03-15", zone: zone), kind: .manual(.km(10_420))))
    #expect(garage.analysis.dailyDistance(today: day("2026-03-15"))?.kilometersPerDay == 30)
  }
}
