import Foundation
import Testing
import VehicleCore

@Suite("Log")
struct LogTests {
  func history(_ garage: Garage) -> VehicleHistory {
    VehicleHistory(vehicle: garage.vehicle, readings: garage.readings, energyEntries: garage.entries, expenses: garage.expenses)
  }

  @Test func groupsByMonthNewestFirst() {
    var garage = Garage()
    garage.fill("2026-01-05", 10_100, 10)
    garage.spend("2026-01-20", 500)
    garage.fill("2026-02-03", 10_400, 20)
    garage.read("2026-02-10", 10_500)
    let months = LogMonth.list([history(garage)])
    #expect(months.map(\.start) == [day("2026-02-01"), day("2026-01-01")])
    #expect(months.map(\.items.count) == [2, 2])
    #expect(months[1].totals["INR"] == Money(1_500, "INR"))
    #expect(months[0].items.first?.id == garage.readings[0].id)
  }

  @Test func currenciesKeepTheirOwnTotal() {
    var garage = Garage()
    garage.spend("2026-01-05", 100)
    garage.spend("2026-01-06", 40, currency: "EUR")
    #expect(LogMonth.list([history(garage)])[0].totals.all == [Money(40, "EUR"), Money(100, "INR")])
  }

  /// 11 pm on 31 January in Tokyo is still January, even though it is early afternoon in London.
  @Test func anEntryStaysInTheMonthWhereItHappened() {
    var garage = Garage()
    garage.spend("2026-01-31", 100)
    garage.expenses[0].moment = Moment(
      date: day("2026-01-31").start(in: TimeZone(identifier: "Asia/Tokyo")!).addingTimeInterval(23 * 3600), timeZoneID: "Asia/Tokyo")
    #expect(LogMonth.list([history(garage)])[0].start == day("2026-01-01"))
  }

  @Test func filters() {
    var (car, bike) = (Garage(), Garage())
    car.fill("2026-01-05", 10_100, 10)
    car.spend("2026-01-06", 100, .parking)
    bike.fill("2026-01-07", 10_100, 5)
    let both = [history(car), history(bike)]
    func ids(_ filter: LogFilter) -> [UUID] { LogMonth.list(both, filter: filter).flatMap { $0.items.map(\.id) } }

    #expect(ids(LogFilter()).count == 3)
    #expect(ids(LogFilter(vehicleIDs: [bike.vehicle.id])) == [bike.entries[0].id])
    #expect(ids(LogFilter(kinds: [.expense(.parking)])) == [car.expenses[0].id])
    #expect(ids(LogFilter(kinds: [.energy])).count == 2)
  }

  @Test(arguments: ["indian oil", "INDIAN", "café", "cafe", "wiper", "brakes"])
  func searchFindsStationsVendorsTitlesAndNotes(_ text: String) {
    var garage = Garage()
    garage.fill("2026-01-05", 10_100, 10)
    garage.entries[0].station = "Indian Oil, Café Road"
    garage.spend("2026-01-06", 100)
    garage.expenses[0].title = "Brakes"
    garage.expenses[0].note = "Also new wiper blades"
    #expect(LogMonth.list([history(garage)], filter: LogFilter(search: text)).flatMap(\.items).count == 1)
  }

  @Test func deletedEntriesDoNotShow() {
    var garage = Garage()
    garage.fill("2026-01-05", 10_100, 10)
    garage.entries[0].stamp.deletedAt = noon("2026-01-06").date
    #expect(LogMonth.list([history(garage)]).isEmpty)
  }
}
