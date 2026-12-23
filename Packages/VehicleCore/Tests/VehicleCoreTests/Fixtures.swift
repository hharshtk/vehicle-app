import Foundation
import VehicleCore

/// Exact decimal from text. Swift's floating-point literals go through `Double`.
func d(_ text: String) -> Decimal { Decimal(string: text)! }

func day(_ text: String) -> CalendarDate { CalendarDate(text)! }

/// Noon on the given day, so tests are readable and never sit on a day boundary.
func noon(_ text: String, zone: String = "UTC") -> Moment {
  Moment(date: day(text).start(in: TimeZone(identifier: zone)!).addingTimeInterval(12 * 3600), timeZoneID: zone)
}

/// Builds a vehicle history in a few readable lines.
struct Garage {
  var vehicle: Vehicle
  var readings: [OdometerReading] = []
  var entries: [EnergyEntry] = []
  var expenses: [Expense] = []

  init(
    start: String = "2026-01-01", odometer: Decimal = 10_000, distance: DistanceUnit = .kilometers,
    energy: EnergySource = .petrol, second: EnergySource? = nil, currency: Currency = "INR",
    expectedMonthly: Decimal? = nil
  ) {
    vehicle = Vehicle(
      name: "Test", bodyType: .hatchback, paintHex: "#C1121F",
      primaryEnergy: energy, secondaryEnergy: second,
      startingOdometer: Distance(odometer, distance), startedAt: noon(start),
      expectedMonthlyDistance: expectedMonthly.map { Distance($0, distance) },
      distanceUnit: distance, currency: currency)
  }

  @discardableResult
  mutating func fill(
    _ date: String, _ odometer: Decimal, _ amount: Decimal, unit: QuantityUnit = .liters,
    price: Decimal = 100, full: Bool = true, missed: Bool = false, source: EnergySource? = nil,
    currency: Currency? = nil
  ) -> UUID {
    let entry = EnergyEntry(
      vehicleID: vehicle.id, moment: noon(date), odometer: Distance(odometer, vehicle.distanceUnit),
      source: source ?? vehicle.primaryEnergy, quantity: Quantity(amount, unit), unitPrice: price,
      total: Money(amount * price, currency ?? vehicle.currency), isFull: full, missedPrevious: missed)
    entries.append(entry)
    return entry.id
  }

  @discardableResult
  mutating func spend(
    _ date: String, _ amount: Decimal, _ category: ExpenseCategory = .service,
    odometer: Decimal? = nil, currency: Currency? = nil
  ) -> UUID {
    let expense = Expense(
      vehicleID: vehicle.id, moment: noon(date), category: category, title: "Expense",
      amount: Money(amount, currency ?? vehicle.currency),
      odometer: odometer.map { Distance($0, vehicle.distanceUnit) })
    expenses.append(expense)
    return expense.id
  }

  mutating func read(_ date: String, _ odometer: Decimal) {
    readings.append(
      OdometerReading(
        vehicleID: vehicle.id, moment: noon(date),
        kind: .manual(Distance(odometer, vehicle.distanceUnit))))
  }

  mutating func replaceOdometer(_ date: String, oldFinal: Decimal, newStart: Decimal) {
    readings.append(
      OdometerReading(
        vehicleID: vehicle.id, moment: noon(date),
        kind: .replacement(
          oldFinal: Distance(oldFinal, vehicle.distanceUnit),
          newStart: Distance(newStart, vehicle.distanceUnit))))
  }

  var analysis: VehicleAnalysis {
    VehicleAnalysis(
      VehicleHistory(vehicle: vehicle, readings: readings, energyEntries: entries, expenses: expenses))
  }

  /// The brief's shared example: 950 km on 65 litres across one full and one partial fill.
  static func brief(missedLast: Bool = false) -> Garage {
    var garage = Garage()
    garage.fill("2026-01-01", 10_000, 40)
    garage.fill("2026-01-10", 10_450, 30)
    garage.fill("2026-01-20", 10_700, 15, full: false)
    garage.fill("2026-01-30", 10_950, 20, missed: missedLast)
    return garage
  }
}

extension Decimal {
  func to(_ places: Int) -> Decimal { rounded(places) }
}
