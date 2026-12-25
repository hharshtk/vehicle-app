import Foundation
import Testing
import VehicleCore
@testable import Features

struct JourneyTests {
  private let format = Format(locale: Example.locale)

  private func legs(_ vehicle: Vehicle, _ entries: [EnergyEntry]) -> [JourneyText] {
    Journey(VehicleAnalysis(VehicleHistory(vehicle: vehicle, energyEntries: entries)), timeZone: Example.zone).rows.compactMap { row in
      if case .leg(let leg) = row.content { JourneyText(leg, vehicle: vehicle, format: format) } else { nil }
    }
  }

  @Test func everyFigureOfADriveHasAName() {
    let car = Example.car()
    let text = legs(car, [Example.fill(car, "2026-10-02", km: 10_100, liters: 30), Example.fill(car, "2026-10-15", km: 10_550, liters: 30)])[0]
    #expect(text.title == "Distance driven")
    #expect(text.distance == "450\u{00A0}km")
    #expect(text.time == "in 13 days")
    #expect(text.figures.map(\.spoken) == ["Fuel efficiency 15.0\u{00A0}km/L", "Fuel cost per km ₹6.67"])
    #expect(text.odometer == .init(from: "10,100", to: "10,550\u{00A0}km"))
    #expect(text.summary == .efficiency(.init(name: "Efficiency", value: "15.0\u{00A0}km/L")))
    #expect(text.change == nil)
    #expect(text.note == nil)
    #expect(text.spoken == "Distance driven 450\u{00A0}km in 13 days, Odometer from 10,100 to 10,550\u{00A0}km, Fuel efficiency 15.0\u{00A0}km/L, Fuel cost per km ₹6.67")
  }

  @Test func everyFigureOfAFillUpHasAName() {
    var car = Example.car()
    let fill = Example.fill(car, "2026-10-02", km: 10_100, liters: 30)
    #expect(JourneyText.figures(fill, vehicle: car, format: format).map(\.spoken) == ["Paid ₹3,000", "Fuel 30\u{00A0}L", "Price per litre ₹100.00"])
    #expect(JourneyText.level(fill) == "Full tank")
    car.secondaryEnergy = .cng
    #expect(JourneyText.figures(fill, vehicle: car, format: format)[1].name == EnergySource.petrol.name)
  }

  @Test func aChangeNamesWhatItIsComparedWith() {
    let car = Example.car()
    let text = legs(car, [
      Example.fill(car, "2026-10-02", km: 10_100, liters: 30), Example.fill(car, "2026-10-12", km: 10_550, liters: 30),
      Example.fill(car, "2026-10-22", km: 11_045, liters: 30), Example.fill(car, "2026-11-02", km: 11_440, liters: 30),
    ])
    #expect(text[2].change == nil)
    #expect(text[1].change == .init(short: "10% better", text: "10% further per litre than the tank before", isBetter: true))
    #expect(text[0].change == .init(short: "16% lower", text: "16% less far per litre than the 2 tanks before", isBetter: false))
  }

  /// Fewer litres per 100 km is better, so the words must not follow the number.
  @Test func litresPer100KilometresReadTheRightWayRound() {
    var car = Example.car()
    car.economyUnit = .litersPer100Km
    let text = legs(car, [
      Example.fill(car, "2026-10-02", km: 10_100, liters: 30), Example.fill(car, "2026-10-12", km: 10_550, liters: 30),
      Example.fill(car, "2026-10-22", km: 11_045, liters: 30),
    ])
    #expect(text[0].figures[0].value == "6.1\u{00A0}L/100 km")
    #expect(text[0].change?.isBetter == true)
  }

  @Test func whatCannotBeMeasuredSaysWhy() {
    let car = Example.car()
    var missed = Example.fill(car, "2026-11-10", km: 11_900, liters: 30)
    missed.missedPrevious = true
    let text = legs(car, [
      Example.fill(car, "2026-10-02", km: 10_100, liters: 30), Example.fill(car, "2026-10-12", km: 10_400, liters: 10, isFull: false),
      Example.fill(car, "2026-10-12", km: 10_550, liters: 20), missed,
    ])
    #expect(text.map(\.figures.count) == [0, 2, 0])
    #expect(text.map(\.note) == [
      "A fill-up was not logged, so efficiency is unknown", "Efficiency and cost cover 2 fill-ups over 450\u{00A0}km",
      "Partial fill: its efficiency is counted with the next full tank",
    ])
    #expect(text[0].summary == .unknown("Efficiency unknown, a fill-up is missing"))
    #expect(text[2].summary == .unknown("Efficiency comes with the next full tank"))
    #expect(text[1].time == "on the same day")
  }

  @Test func readingsThatDoNotMatchShowOnlyTheTime() {
    let car = Example.car()
    let text = legs(car, [Example.fill(car, "2026-10-02", km: 90_000, liters: 30), Example.fill(car, "2026-10-12", km: 10_550, liters: 30)])[0]
    #expect(text.distance == nil)
    #expect(text.spoken == "Distance unknown over 10 days, Odometer from 90,000 to 10,550\u{00A0}km, The odometer readings do not match. Check them in both fill-ups.")
  }

  @Test func aMonthInOneLine() {
    let car = Example.car()
    let history = VehicleHistory(
      vehicle: car,
      energyEntries: [Example.fill(car, "2026-10-02", km: 10_100, liters: 30), Example.fill(car, "2026-10-15", km: 10_550, liters: 30)],
      expenses: [Expense(vehicleID: car.id, moment: Example.moment("2026-10-20"), category: .tolls, title: "", amount: Money(185, "INR"))])
    let months = Journey(VehicleAnalysis(history), timeZone: Example.zone).rows.compactMap { row -> String? in
      if case .month(let month) = row.content { JourneyText.summary(month, vehicle: car, format: format) } else { nil }
    }
    #expect(months == ["About 550\u{00A0}km · ₹6,000 fuel · ₹185 other"])
  }

  @Test func onlyWhatSetsAFillUpApartIsRemarked() {
    var car = Example.car()
    let (full, partial) = (Example.fill(car, "2026-10-02", km: 10_100, liters: 30), Example.fill(car, "2026-10-03", km: 10_200, liters: 5, isFull: false))
    #expect(JourneyText.remark(full, vehicle: car).isEmpty)
    #expect(JourneyText.remark(partial, vehicle: car) == "Partial fill")
    #expect(JourneyText.bought(full, format: format) == "for 30\u{00A0}L")
    #expect(JourneyText.price(full, format: format) == "₹100.00 per litre")
    car.secondaryEnergy = .cng
    #expect(JourneyText.remark(full, vehicle: car) == EnergySource.petrol.name)
  }
}
