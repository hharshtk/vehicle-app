import Foundation
import Testing
import VehicleCore
@testable import Features

struct JourneyTests {
  private let format = Format(locale: Example.locale)

  private func legs(_ vehicle: Vehicle, _ entries: [EnergyEntry]) -> [JourneyText] {
    Journey(VehicleAnalysis(VehicleHistory(vehicle: vehicle, energyEntries: entries))).rows.compactMap { row in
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
    #expect(text.change == nil)
    #expect(text.note == nil)
    #expect(text.spoken == "Distance driven 450\u{00A0}km in 13 days, Fuel efficiency 15.0\u{00A0}km/L, Fuel cost per km ₹6.67")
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
    #expect(text[1].change == .init(text: "10% further per litre than the tank before", isBetter: true))
    #expect(text[0].change == .init(text: "16% less far per litre than the 2 tanks before", isBetter: false))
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
    #expect(text[1].time == "on the same day")
  }

  @Test func readingsThatDoNotMatchShowOnlyTheTime() {
    let car = Example.car()
    let text = legs(car, [Example.fill(car, "2026-10-02", km: 90_000, liters: 30), Example.fill(car, "2026-10-12", km: 10_550, liters: 30)])[0]
    #expect(text.distance == nil)
    #expect(text.spoken == "Distance unknown 10 days between fill-ups, The odometer readings do not match. Check them in both fill-ups.")
  }
}
