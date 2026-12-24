import Foundation
import Testing
import VehicleCore

@Suite("Units for a region")
struct RegionTests {
  struct Case: Sendable {
    let locale: String
    let distance: DistanceUnit
    let volume: QuantityUnit
    let economy: EconomyUnit
    let electric: EconomyUnit
    let currency: Currency
  }

  @Test(arguments: [
    Case(locale: "en_IN", distance: .kilometers, volume: .liters, economy: .kmPerLiter, electric: .kmPerKWh, currency: "INR"),
    Case(locale: "hi_IN", distance: .kilometers, volume: .liters, economy: .kmPerLiter, electric: .kmPerKWh, currency: "INR"),
    Case(locale: "en_US", distance: .miles, volume: .usGallons, economy: .mpgUS, electric: .milesPerKWh, currency: "USD"),
    Case(locale: "en_GB", distance: .miles, volume: .liters, economy: .mpgUK, electric: .milesPerKWh, currency: "GBP"),
    Case(locale: "de_DE", distance: .kilometers, volume: .liters, economy: .litersPer100Km, electric: .kWhPer100Km, currency: "EUR"),
    Case(locale: "en_CA", distance: .kilometers, volume: .liters, economy: .litersPer100Km, electric: .kWhPer100Km, currency: "CAD"),
    Case(locale: "pt_BR", distance: .kilometers, volume: .liters, economy: .kmPerLiter, electric: .kmPerKWh, currency: "BRL"),
    Case(locale: "ja_JP", distance: .kilometers, volume: .liters, economy: .kmPerLiter, electric: .kmPerKWh, currency: "JPY"),
  ])
  func defaults(_ expected: Case) {
    let region = RegionDefaults(locale: Locale(identifier: expected.locale))
    #expect(region.distance == expected.distance)
    #expect(region.volume == expected.volume)
    #expect(region.economy(for: .petrol) == expected.economy)
    #expect(region.economy(for: .electric) == expected.electric)
    #expect(region.currency == expected.currency)
  }

  @Test func aRegionWithoutACurrencyStillGetsOne() {
    #expect(RegionDefaults(locale: Locale(identifier: "en")).currency.rawValue.count == 3)
  }

  @Test func everyFuelHasAUnit() {
    let garage = Garage()
    #expect(garage.vehicle.quantityUnit(for: .petrol) == .liters)
    #expect(garage.vehicle.quantityUnit(for: .cng) == .kilograms)
    #expect(garage.vehicle.quantityUnit(for: .electric) == .kilowattHours)
  }
}
