import Foundation
import VehicleCore
import VehicleData
@testable import Features

/// One fixed day in India, so every test sees the same dates and separators.
enum Example {
  static let zone = TimeZone(identifier: "Asia/Kolkata")!
  static let today = CalendarDate("2026-12-24")!
  static let locale = Locale(identifier: "en_IN")

  static func date(_ day: String, hour: Double = 12) -> Date {
    CalendarDate(day)!.start(in: zone).addingTimeInterval(hour * 3600)
  }

  static func moment(_ day: String, hour: Double = 12) -> Moment {
    Moment(date: date(day, hour: hour), timeZoneID: zone.identifier)
  }

  static func context(_ locale: Locale = locale) -> AppContext {
    AppContext(now: { date("2026-12-24") }, timeZone: { zone }, locale: locale)
  }

  static func car(second: EnergySource? = nil) -> Vehicle {
    Vehicle(
      name: "Ruby", bodyType: .hatchback, paintHex: "#C8102E", primaryEnergy: .petrol, secondaryEnergy: second,
      primaryCapacity: Quantity(40, .liters), startingOdometer: .km(10_000), startedAt: moment("2026-10-01"), currency: "INR")
  }

  static func fill(
    _ vehicle: Vehicle, _ day: String, km: Decimal, liters: Decimal, price: Decimal = 100, isFull: Bool = true, station: String = ""
  ) -> EnergyEntry {
    EnergyEntry(
      vehicleID: vehicle.id, moment: moment(day), odometer: .km(km), source: .petrol, quantity: Quantity(liters, .liters),
      unitPrice: price, total: Money(liters * price, "INR"), calculatedField: .total, isFull: isFull, station: station)
  }

  static func snapshot(_ history: VehicleHistory) async -> VehicleSnapshot {
    await GarageSnapshot.make(GarageContents(histories: [history]), today: today, timeZone: zone).vehicles[0]
  }

  // MARK: A whole garage in memory

  static func store(_ records: [any VehicleRecord]) async throws -> SQLiteGarageStore {
    let store = try SQLiteGarageStore.inMemory()
    try await store.save(records)
    return store
  }

  @MainActor static func preferences() -> Preferences { Preferences(UserDefaults(suiteName: "tests-\(UUID())")!) }

  /// The app's own model, opened and ready.
  @MainActor static func model(
    _ records: [any VehicleRecord], notifications: any ReminderQueue = SilentQueue(), stations: StationServices = .sample()
  ) async throws -> GarageModel {
    let store = try await store(records)
    let model = GarageModel(context: context(), preferences: preferences(), notifications: notifications, stations: stations) { store }
    await model.start()
    return model
  }
}

struct SilentQueue: ReminderQueue {
  func permission() async -> ReminderPermission { .notAsked }
  func askPermission() async -> Bool { false }
  func replace(with requests: [ReminderRequest], openTopics: Set<String>) async {}
  func postpone(_ request: ReminderRequest, to day: CalendarDate) async {}
}

extension DueItem {
  var period: PaymentPeriod? { if case .payment(_, let period) = subject { period } else { nil } }
}
