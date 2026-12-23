import Foundation

public enum DistanceUnit: String, Codable, CaseIterable, Sendable {
  case kilometers = "km"
  case miles = "mi"

  public var kilometersPerUnit: Decimal {
    switch self {
    case .kilometers: 1
    case .miles: .exact("1.609344")
    }
  }

  public func from(kilometers: Decimal) -> Decimal {
    self == .kilometers ? kilometers : kilometers / kilometersPerUnit
  }
}

/// A distance exactly as it was typed. Kilometres are derived, so the two can never disagree.
public struct Distance: Hashable, Codable, Sendable {
  public var value: Decimal
  public var unit: DistanceUnit

  public init(_ value: Decimal, _ unit: DistanceUnit) {
    self.value = value
    self.unit = unit
  }

  public static func km(_ value: Decimal) -> Distance { Distance(value, .kilometers) }

  public var kilometers: Decimal { unit == .kilometers ? value : value * unit.kilometersPerUnit }

  /// The typed value when the unit matches, otherwise a conversion.
  public func value(in unit: DistanceUnit) -> Decimal {
    unit == self.unit ? value : unit.from(kilometers: kilometers)
  }
}

public enum EnergyDimension: String, Codable, Sendable {
  case volume, mass, energy
}

public enum QuantityUnit: String, Codable, CaseIterable, Sendable {
  case liters = "L"
  case usGallons = "galUS"
  case ukGallons = "galUK"
  case kilograms = "kg"
  case kilowattHours = "kWh"

  public var dimension: EnergyDimension {
    switch self {
    case .liters, .usGallons, .ukGallons: .volume
    case .kilograms: .mass
    case .kilowattHours: .energy
    }
  }

  /// Litres, kilograms or kilowatt-hours in one unit.
  public var canonicalPerUnit: Decimal {
    switch self {
    case .liters, .kilograms, .kilowattHours: 1
    case .usGallons: .exact("3.785411784")
    case .ukGallons: .exact("4.54609")
    }
  }
}

/// An amount of fuel or electricity exactly as it was typed.
public struct Quantity: Hashable, Codable, Sendable {
  public var value: Decimal
  public var unit: QuantityUnit

  public init(_ value: Decimal, _ unit: QuantityUnit) {
    self.value = value
    self.unit = unit
  }

  /// Litres, kilograms or kilowatt-hours.
  public var canonical: Decimal { value * unit.canonicalPerUnit }

  /// `nil` when the units measure different things, such as kilograms and litres.
  public func value(in unit: QuantityUnit) -> Decimal? {
    if unit == self.unit { return value }
    guard unit.dimension == self.unit.dimension else { return nil }
    return canonical / unit.canonicalPerUnit
  }
}
