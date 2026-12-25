import Foundation
import Testing
import VehicleCore

@Suite("Stations")
struct StationTests {
  private func history(_ garage: Garage) -> VehicleHistory { VehicleHistory(vehicle: garage.vehicle, energyEntries: garage.entries) }

  /// Fills up and links the fill to a place.
  private func fill(
    _ garage: inout Garage, _ date: String, at placeID: String?, price: Decimal, unit: QuantityUnit = .liters, source: EnergySource? = nil,
    currency: Currency? = nil
  ) -> UUID {
    let id = garage.fill(date, 10_000 + Decimal(garage.entries.count) * 100, 30, unit: unit, price: price, source: source, currency: currency)
    garage.entries[garage.entries.count - 1].station = "Lake Road"
    garage.entries[garage.entries.count - 1].stationPlaceID = placeID
    return id
  }

  private let petrol = StationVisits.Fuel(source: .petrol, unit: .liters, currency: "INR")

  @Test func theNewestFillAtThePlaceGivesThePrice() {
    var garage = Garage()
    _ = fill(&garage, "2026-02-01", at: "A", price: d("104.5"))
    _ = fill(&garage, "2026-01-05", at: "A", price: 101)
    _ = fill(&garage, "2026-02-10", at: "B", price: 99)
    let visits = StationVisits([history(garage)])
    #expect(visits.lastFill(at: ["A"], of: petrol)?.unitPrice == d("104.5"))
    #expect(visits.lastFill(at: ["B"], of: petrol)?.unitPrice == 99)
    #expect(visits.lastFill(at: ["C"], of: petrol) == nil)
    #expect(visits.lastFill(at: [], of: petrol) == nil)
  }

  /// Apple may give one place several IDs, and the main one can change.
  @Test func anAlternateIdentifierIsTheSamePlace() {
    var garage = Garage()
    _ = fill(&garage, "2026-01-05", at: "OLD", price: 101)
    _ = fill(&garage, "2026-01-20", at: "NEW", price: 103)
    let visits = StationVisits([history(garage)])
    #expect(visits.lastFill(at: ["NEW", "OLD"], of: petrol)?.unitPrice == 103)
    #expect(visits.lastFill(at: ["OLD", "NEW"], of: petrol)?.unitPrice == 103)
    #expect(visits.lastFill(at: ["OTHER", "OLD"], of: petrol)?.unitPrice == 101)
  }

  @Test func onlyTheSameFuelUnitAndCurrencyCompare() {
    var garage = Garage(second: .cng)
    _ = fill(&garage, "2026-01-01", at: "A", price: 100)
    _ = fill(&garage, "2026-01-02", at: "A", price: 80, unit: .kilograms, source: .cng)
    _ = fill(&garage, "2026-01-03", at: "A", price: 400, unit: .usGallons)
    _ = fill(&garage, "2026-01-04", at: "A", price: 2, currency: "EUR")
    _ = fill(&garage, "2026-01-05", at: "A", price: 90, source: .diesel)
    let visits = StationVisits([history(garage)])
    #expect(visits.lastFill(at: ["A"], of: petrol)?.unitPrice == 100)
    #expect(visits.lastFill(at: ["A"], of: .init(source: .cng, unit: .kilograms, currency: "INR"))?.unitPrice == 80)
    #expect(visits.lastFill(at: ["A"], of: .init(source: .petrol, unit: .usGallons, currency: "INR"))?.unitPrice == 400)
    #expect(visits.lastFill(at: ["A"], of: .init(source: .petrol, unit: .liters, currency: "EUR"))?.unitPrice == 2)
    #expect(visits.lastFill(at: ["A"], of: .init(source: .lpg, unit: .liters, currency: "INR")) == nil)
  }

  /// The owner was there, whichever vehicle they drove.
  @Test func everyVehicleOfTheOwnerCounts() {
    var (car, bike) = (Garage(), Garage())
    _ = fill(&car, "2026-01-05", at: "A", price: 101)
    _ = fill(&bike, "2026-01-09", at: "A", price: 102)
    #expect(StationVisits([history(car), history(bike)]).lastFill(at: ["A"], of: petrol)?.unitPrice == 102)
  }

  /// An old entry shows the price before it, never its own or a later one.
  @Test func anEntryIsNotComparedWithItselfOrTheFuture() {
    var garage = Garage()
    _ = fill(&garage, "2026-01-01", at: "A", price: 100)
    let edited = fill(&garage, "2026-01-10", at: "A", price: 105)
    _ = fill(&garage, "2026-01-20", at: "A", price: 110)
    let visits = StationVisits([history(garage)])
    #expect(visits.lastFill(at: ["A"], of: petrol, before: noon("2026-01-10").date, excluding: edited)?.unitPrice == 100)
    #expect(visits.lastFill(at: ["A"], of: petrol, before: noon("2026-01-01").date, excluding: garage.entries[0].id) == nil)
  }

  @Test func deletedFreeAndUnlinkedFillsAreLeftOut() {
    var garage = Garage()
    _ = fill(&garage, "2026-01-01", at: "A", price: 100)
    _ = fill(&garage, "2026-01-02", at: "A", price: 0)
    _ = fill(&garage, "2026-01-03", at: nil, price: 120)
    _ = fill(&garage, "2026-01-04", at: "A", price: 130)
    garage.entries[3].stamp.deletedAt = noon("2026-01-05").date
    #expect(StationVisits([history(garage)]).lastFill(at: ["A"], of: petrol)?.unitPrice == 100)
  }

  // MARK: The link of a name

  @Test func anotherNameLosesTheLink() {
    let station = Station(name: "Lake Road", placeID: "A")
    #expect(station.renamed("Hill Stop") == Station(name: "Hill Stop"))
    #expect(station.renamed("") == Station(name: ""))
    #expect(station.renamed("  Lake Road ") == station)
  }

  @Test func aLinkNeedsANameAndAnID() {
    #expect(Station(name: "Lake Road", placeID: "").placeID == nil)
    #expect(Station(name: " ", placeID: "A").placeID == nil)
  }

  // MARK: Backups

  @Test func anEntryWithoutTheFieldStillReads() throws {
    var garage = Garage()
    _ = fill(&garage, "2026-01-01", at: "A", price: 100)
    let data = try JSONEncoder().encode(garage.entries[0])
    #expect(try JSONDecoder().decode(EnergyEntry.self, from: data) == garage.entries[0])

    var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(object.removeValue(forKey: "stationPlaceID") as? String == "A")
    let old = try JSONDecoder().decode(EnergyEntry.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(old.stationPlaceID == nil)
    #expect(old.station == "Lake Road")
  }
}
