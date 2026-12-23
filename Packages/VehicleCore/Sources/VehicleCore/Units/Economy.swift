import Foundation

public enum EconomyUnit: String, Codable, CaseIterable, Sendable {
  case kmPerLiter, litersPer100Km, mpgUS, mpgUK
  case kmPerKg, kgPer100Km, milesPerKg
  case kmPerKWh, milesPerKWh, whPerKm, kWhPer100Km

  public var dimension: EnergyDimension {
    switch self {
    case .kmPerLiter, .litersPer100Km, .mpgUS, .mpgUK: .volume
    case .kmPerKg, .kgPer100Km, .milesPerKg: .mass
    case .kmPerKWh, .milesPerKWh, .whPerKm, .kWhPer100Km: .energy
    }
  }

  public var lowerIsBetter: Bool {
    switch self {
    case .litersPer100Km, .kgPer100Km, .whPerKm, .kWhPer100Km: true
    default: false
    }
  }

  /// The usual figure for a vehicle's units. British owners buy litres and think in mpg.
  public static func standard(
    for dimension: EnergyDimension, distance: DistanceUnit, volume: QuantityUnit
  ) -> EconomyUnit {
    switch (dimension, distance) {
    case (.volume, .kilometers): .kmPerLiter
    case (.volume, .miles): volume == .usGallons ? .mpgUS : .mpgUK
    case (.mass, .kilometers): .kmPerKg
    case (.mass, .miles): .milesPerKg
    case (.energy, .kilometers): .kmPerKWh
    case (.energy, .miles): .milesPerKWh
    }
  }
}

/// Distance and fuel kept as totals, so averages are always weighted correctly.
public struct Economy: Hashable, Sendable {
  public let kilometers: Decimal
  /// Litres, kilograms or kilowatt-hours.
  public let quantity: Decimal
  public let dimension: EnergyDimension

  public init(kilometers: Decimal, quantity: Decimal, dimension: EnergyDimension) {
    self.kilometers = kilometers
    self.quantity = quantity
    self.dimension = dimension
  }

  private var kilometersPerUnit: Decimal { quantity > 0 ? kilometers / quantity : 0 }

  /// `nil` when the unit does not fit the fuel, or there is nothing to divide by.
  public func value(in unit: EconomyUnit) -> Decimal? {
    guard unit.dimension == dimension, kilometers > 0, quantity > 0 else { return nil }
    let miles = DistanceUnit.miles.from(kilometers: kilometers)
    return switch unit {
    case .kmPerLiter, .kmPerKg, .kmPerKWh: kilometers / quantity
    case .litersPer100Km, .kgPer100Km, .kWhPer100Km: quantity * 100 / kilometers
    case .mpgUS: miles * QuantityUnit.usGallons.canonicalPerUnit / quantity
    case .mpgUK: miles * QuantityUnit.ukGallons.canonicalPerUnit / quantity
    case .milesPerKg, .milesPerKWh: miles / quantity
    case .whPerKm: quantity * 1_000 / kilometers
    }
  }

  /// How much further each unit of fuel went: 0.06 means 6% further. Positive is better in every unit.
  public func improvement(over other: Economy) -> Decimal {
    guard other.kilometersPerUnit > 0 else { return 0 }
    return kilometersPerUnit / other.kilometersPerUnit - 1
  }

  public func isBetter(than other: Economy) -> Bool { kilometersPerUnit > other.kilometersPerUnit }
}
