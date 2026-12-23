import Foundation
import Testing
import VehicleCore

/// One test for each row of the required table in docs/SPEC.md, "Calculation rules".
@Suite("Required cases from the brief")
struct BriefTests {
  @Test func twoFullFills() throws {
    var garage = Garage()
    garage.fill("2026-01-01", 10_000, 40)
    garage.fill("2026-01-10", 10_450, 30)
    let economy = try #require(garage.analysis.mileage.latest?.economy)
    #expect(economy.value(in: .kmPerLiter)?.to(2) == 15)
    #expect(economy.value(in: .litersPer100Km)?.to(2) == d("6.67"))
    #expect(economy.value(in: .mpgUS)?.to(2) == d("35.28"))
    #expect(economy.value(in: .mpgUK)?.to(2) == d("42.37"))
  }

  @Test func partialFillBetween() throws {
    let mileage = Garage.brief().analysis.mileage
    #expect(mileage.segments.count == 2)
    let last = try #require(mileage.latest)
    #expect(last.kilometers == 500)
    #expect(last.quantity == 35)
    #expect(last.economy?.value(in: .kmPerLiter)?.to(2) == d("14.29"))
  }

  @Test func averageUsesTotalsAndNotTheMeanOfFigures() throws {
    let average = try #require(Garage.brief().analysis.mileage.average)
    #expect(average.kilometers == 950)
    #expect(average.quantity == 65)
    #expect(average.value(in: .kmPerLiter)?.to(2) == d("14.62"))
    #expect(average.value(in: .kmPerLiter)?.to(2) != d("14.64"))
  }

  @Test func missedFill() throws {
    let mileage = Garage.brief(missedLast: true).analysis.mileage
    #expect(mileage.segments.last?.status == .invalid(.missedFill))
    #expect(mileage.segments.last?.economy == nil)
    #expect(mileage.average?.value(in: .kmPerLiter)?.to(2) == 15)
  }

  @Test func ukUnits() throws {
    var garage = Garage(odometer: 1_000, distance: .miles, currency: "GBP")
    garage.fill("2026-01-01", 1_000, 40)
    garage.fill("2026-01-10", 1_300, d("34.1"))
    #expect(garage.analysis.mileage.average?.value(in: .mpgUK)?.to(2) == d("39.99"))
  }

  @Test func usUnits() throws {
    var garage = Garage(odometer: 1_000, distance: .miles, currency: "USD")
    garage.fill("2026-01-01", 1_000, 12, unit: .usGallons)
    garage.fill("2026-01-10", 1_320, 10, unit: .usGallons)
    #expect(garage.analysis.mileage.average?.value(in: .mpgUS)?.to(1) == 32)
  }

  @Test func electric() throws {
    var garage = Garage(energy: .electric)
    garage.fill("2026-01-01", 10_000, 50, unit: .kilowattHours)
    garage.fill("2026-01-10", 10_300, 48, unit: .kilowattHours)
    let economy = try #require(garage.analysis.mileage.average)
    #expect(economy.value(in: .kmPerKWh)?.to(2) == d("6.25"))
    #expect(economy.value(in: .whPerKm)?.to(0) == 160)
    #expect(economy.value(in: .milesPerKWh)?.to(2) == d("3.88"))
  }

  @Test func fuelCostPerKilometer() throws {
    let cost = try #require(Garage.brief().analysis.mileage.fuelCost)
    #expect(cost.per(.kilometers).to(2) == d("6.84"))
  }

  @Test func runningCostPerKilometer() throws {
    var garage = Garage.brief()
    garage.spend("2026-01-15", 4_000)
    let cost = try #require(garage.analysis.runningCost())
    #expect(cost.per(.kilometers).to(2) == d("11.05"))
  }

  @Test func servicePrediction() throws {
    var garage = Garage(start: "2026-10-01", odometer: 20_000)
    garage.read("2026-11-30", 21_800)
    let plan = ServicePlan(
      vehicleID: garage.vehicle.id, item: .oil, everyDistance: .km(3_000), everyMonths: 5,
      startedOn: day("2026-10-01"), startedAt: .km(20_000))
    let forecast = garage.analysis.forecast(for: plan, today: day("2026-12-10"))
    #expect(forecast.dailyDistance?.kilometersPerDay == 30)
    #expect(forecast.estimatedKilometersToday == 22_100)
    #expect(forecast.dueKilometers == 23_000)
    #expect(forecast.dueByTime == day("2027-03-01"))
    #expect(forecast.dueDate == day("2027-01-09"))
    #expect(forecast.trigger == .distance)
    #expect(forecast.isEstimated)
  }

  @Test func paymentOnThe31st() {
    let rule = RecurrenceRule(frequency: .monthly, start: day("2027-01-31"), anchorDay: 31)
    let dates = rule.dueDates(from: day("2027-01-01"), through: day("2027-04-30"))
    #expect(dates == [day("2027-01-31"), day("2027-02-28"), day("2027-03-31"), day("2027-04-30")])
  }
}
