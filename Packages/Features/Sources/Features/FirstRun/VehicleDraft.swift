import DesignSystem
import Foundation
import Observation
import VehicleCore

/// A vehicle while it is being described, for a new one or an edit.
@MainActor @Observable
final class VehicleDraft {
  private let original: Vehicle?
  private let format: Format

  var bodyType: BodyType
  var paint: RGB
  var name = ""
  var odometer = ""
  var make = ""
  var model = ""
  var year = ""
  var registration = ""
  var primary: EnergySource { didSet { if second == primary { second = nil } } }
  var second: EnergySource?
  var isHybrid = false
  var capacity = ""
  var secondCapacity = ""
  var expectedMonthly = ""
  /// The unit of the starting reading. It follows `distanceUnit` only while the vehicle is new.
  var odometerUnit: DistanceUnit
  var distanceUnit: DistanceUnit {
    didSet {
      guard distanceUnit != oldValue else { return }
      economyUnit = usualEconomyUnit
      if original == nil { odometerUnit = distanceUnit }
      expectedMonthly = converted(expectedMonthly) { Distance($0, oldValue).value(in: distanceUnit).rounded(0) }
    }
  }
  var volumeUnit: QuantityUnit {
    didSet {
      guard volumeUnit != oldValue else { return }
      economyUnit = usualEconomyUnit
      if primary.dimension == .volume { capacity = converted(capacity) { Quantity($0, oldValue).value(in: volumeUnit)?.rounded(1) } }
      if second?.dimension == .volume {
        secondCapacity = converted(secondCapacity) { Quantity($0, oldValue).value(in: volumeUnit)?.rounded(1) }
      }
    }
  }
  var economyUnit: EconomyUnit
  var currency: Currency

  /// A new vehicle with the units of this region.
  init(region: RegionDefaults, format: Format) {
    original = nil
    self.format = format
    bodyType = .hatchback
    paint = Paint.red.rgb
    primary = .petrol
    odometerUnit = region.distance
    distanceUnit = region.distance
    volumeUnit = region.volume
    economyUnit = region.economy(for: .petrol)
    currency = region.currency
    self.region = region
  }

  init(_ vehicle: Vehicle, region: RegionDefaults, format: Format) {
    original = vehicle
    self.format = format
    self.region = region
    bodyType = vehicle.bodyType
    paint = RGB(hex: vehicle.paintHex) ?? Paint.gray.rgb
    name = vehicle.name
    odometer = format.editable(vehicle.startingOdometer.value)
    make = vehicle.make
    model = vehicle.model
    year = vehicle.year.map(String.init) ?? ""
    registration = vehicle.registration
    primary = vehicle.primaryEnergy
    second = vehicle.secondaryEnergy
    isHybrid = vehicle.isHybrid
    capacity = vehicle.primaryCapacity.map { format.editable($0.value) } ?? ""
    secondCapacity = vehicle.secondaryCapacity.map { format.editable($0.value) } ?? ""
    expectedMonthly = vehicle.expectedMonthlyDistance.map { format.editable($0.value) } ?? ""
    odometerUnit = vehicle.startingOdometer.unit
    distanceUnit = vehicle.distanceUnit
    volumeUnit = vehicle.volumeUnit
    economyUnit = vehicle.economyUnit
    currency = vehicle.currency
  }

  private let region: RegionDefaults

  /// "Red hatchback". Used when no name is typed, so a name is never in the way.
  var suggestedName: String {
    guard let paint = Paint.allCases.first(where: { $0.rgb == paint }) else { return bodyType.name }
    return String(localized: "\(paint.name) \(bodyType.name.lowercased())", comment: "Suggested vehicle name: colour, then body type, such as Red hatchback")
  }

  func choose(_ source: EnergySource) {
    primary = source
    economyUnit = usualEconomyUnit
  }

  private func converted(_ text: String, _ convert: (Decimal) -> Decimal?) -> String {
    format.decimal(from: text).flatMap(convert).map { format.editable($0) } ?? text
  }

  private var usualEconomyUnit: EconomyUnit {
    // The region's habit applies while its own units are used.
    distanceUnit == region.distance && volumeUnit == region.volume
      ? region.economy(for: primary) : .standard(for: primary.dimension, distance: distanceUnit, volume: volumeUnit)
  }

  /// Units that make sense for the chosen fuel.
  var economyUnits: [EconomyUnit] { EconomyUnit.allCases.filter { $0.dimension == primary.dimension } }

  func unit(for source: EnergySource) -> QuantityUnit {
    switch source.dimension {
    case .volume: volumeUnit
    case .mass: .kilograms
    case .energy: .kilowattHours
    }
  }

  var isComplete: Bool { format.decimal(from: odometer) != nil }

  /// `nil` until the odometer is filled in.
  func vehicle(at moment: Moment) -> Vehicle? {
    guard let reading = format.decimal(from: odometer) else { return nil }
    func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    func amount(_ text: String, _ source: EnergySource?) -> Quantity? {
      guard let source, let value = format.decimal(from: text), value > 0 else { return nil }
      return Quantity(value, unit(for: source))
    }

    var vehicle =
      original
      ?? Vehicle(
        name: "", bodyType: bodyType, paintHex: "", primaryEnergy: primary, startingOdometer: Distance(reading, odometerUnit),
        startedAt: moment, currency: currency)
    vehicle.name = trimmed(name).isEmpty ? suggestedName : trimmed(name)
    vehicle.bodyType = bodyType
    vehicle.paintHex = paint.hex
    (vehicle.make, vehicle.model, vehicle.registration) = (trimmed(make), trimmed(model), trimmed(registration))
    vehicle.year = Int(trimmed(year)).flatMap { (1900...2100).contains($0) ? $0 : nil }
    (vehicle.primaryEnergy, vehicle.secondaryEnergy, vehicle.isHybrid) = (primary, second, isHybrid)
    vehicle.primaryCapacity = amount(capacity, primary)
    vehicle.secondaryCapacity = amount(secondCapacity, second)
    vehicle.startingOdometer = Distance(reading, odometerUnit)
    vehicle.expectedMonthlyDistance = format.decimal(from: expectedMonthly).flatMap { $0 > 0 ? Distance($0, distanceUnit) : nil }
    (vehicle.distanceUnit, vehicle.volumeUnit, vehicle.economyUnit) = (distanceUnit, volumeUnit, economyUnit)
    vehicle.currency = currency
    return vehicle
  }
}
