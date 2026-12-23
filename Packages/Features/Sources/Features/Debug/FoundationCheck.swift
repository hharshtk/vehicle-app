import Foundation
import VehicleCore
import VehicleData

/// Saves the brief's example vehicle to a real database file, reads it back and compares the results.
/// The oil service is an extra example, worked out by hand.
struct FoundationCheck: Sendable {
  struct Result: Identifiable, Sendable {
    let name: String
    let expected: String
    let actual: String
    var id: String { name }
    var passed: Bool { expected == actual }
  }

  let results: [Result]
  let entryCount: Int
  let loadTime: Duration

  @concurrent
  static func run() async throws -> FoundationCheck {
    let folder = FileManager.default.temporaryDirectory.appending(path: "check-\(UUID())")
    defer { try? FileManager.default.removeItem(at: folder) }

    let vehicle = sampleVehicle()
    let sample = folder.appending(path: "sample.sqlite")
    try await SQLiteGarageStore.open(at: sample).save(records(for: vehicle))
    // Opened again on purpose, so this also shows that data survives a restart.
    guard let history = try await SQLiteGarageStore.open(at: sample).history(of: vehicle.id) else {
      throw CocoaError(.fileReadCorruptFile)
    }

    let large = try SQLiteGarageStore.open(at: folder.appending(path: "large.sqlite"))
    try await large.save(manyRecords())
    var count = 0
    let time = try await ContinuousClock().measure {
      for history in try await large.histories() {
        count += history.energyEntries.count
        _ = VehicleAnalysis(history).runningCost()
      }
    }
    return FoundationCheck(results: results(for: history), entryCount: count, loadTime: time)
  }

  private static func results(for history: VehicleHistory) -> [Result] {
    let analysis = VehicleAnalysis(history)
    let mileage = analysis.mileage
    func text(_ value: Decimal?, _ places: Int = 2) -> String {
      value?.rounded(places).formatted(.number.precision(.fractionLength(places)).locale(Locale(identifier: "en_US"))) ?? "–"
    }
    let forecast = history.servicePlans.first.map { analysis.forecast(for: $0, today: date(2026, 2, 9)) }
    return [
      Result(name: "Last tank, km/L", expected: "14.29", actual: text(mileage.latest?.economy?.value(in: .kmPerLiter))),
      Result(name: "Average, km/L", expected: "14.62", actual: text(mileage.average?.value(in: .kmPerLiter))),
      Result(name: "Best tank, L/100 km", expected: "6.67", actual: text(mileage.best?.economy?.value(in: .litersPer100Km))),
      Result(name: "Best tank, mpg US", expected: "35.28", actual: text(mileage.best?.economy?.value(in: .mpgUS))),
      Result(name: "Fuel cost per km", expected: "6.84", actual: text(mileage.fuelCost?.per(.kilometers))),
      Result(name: "Running cost per km", expected: "11.05", actual: text(analysis.runningCost()?.per(.kilometers))),
      // 950 km in 30 days, with 2,050 km left on 31 January: 64 whole days later.
      Result(name: "Oil service, estimated", expected: "2026-04-05", actual: forecast?.dueDate?.description ?? "–"),
    ]
  }

  // MARK: Sample data

  private static func date(_ year: Int, _ month: Int, _ day: Int) -> CalendarDate {
    CalendarDate(year: year, month: month, day: day) ?? CalendarDate(Date(), in: .gmt)
  }

  private static func moment(_ date: CalendarDate) -> Moment {
    Moment(date: date.start(in: .gmt).addingTimeInterval(43_200), timeZoneID: "GMT")
  }

  private static func sampleVehicle(name: String = "Sample") -> Vehicle {
    Vehicle(
      name: name, bodyType: .hatchback, paintHex: "#2563C9", primaryEnergy: .petrol, startingOdometer: .km(10_000),
      startedAt: moment(date(2026, 1, 1)), currency: "INR")
  }

  private static func fill(_ vehicle: Vehicle, _ day: CalendarDate, _ odometer: Int, _ liters: Int, full: Bool = true) -> EnergyEntry {
    EnergyEntry(
      vehicleID: vehicle.id, moment: moment(day), odometer: .km(Decimal(odometer)), source: .petrol,
      quantity: Quantity(Decimal(liters), .liters), unitPrice: 100, total: Money(Decimal(liters * 100), "INR"), isFull: full)
  }

  private static func records(for vehicle: Vehicle) -> [any VehicleRecord] {
    [
      vehicle,
      fill(vehicle, date(2026, 1, 1), 10_000, 40),
      fill(vehicle, date(2026, 1, 11), 10_450, 30),
      fill(vehicle, date(2026, 1, 21), 10_700, 15, full: false),
      fill(vehicle, date(2026, 1, 31), 10_950, 20),
      Expense(
        vehicleID: vehicle.id, moment: moment(date(2026, 1, 15)), category: .service, title: "Service",
        amount: Money(4_000, "INR")),
      ServicePlan(
        vehicleID: vehicle.id, item: .oil, everyDistance: .km(3_000), startedOn: date(2026, 1, 1),
        startedAt: .km(10_000)),
    ]
  }

  private static func manyRecords() -> [any VehicleRecord] {
    let first = date(2017, 1, 1)
    return (1...10).flatMap { number -> [any VehicleRecord] in
      let vehicle = sampleVehicle(name: "Vehicle \(number)")
      return [vehicle]
        + (0..<500).map { fill(vehicle, first.adding(days: $0 * 7), 10_000 + $0 * 420, 30, full: $0 % 4 != 3) }
    }
  }
}
