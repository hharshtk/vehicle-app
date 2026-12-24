import Foundation

/// Units and currency people expect in a region. The owner can change each of them.
public struct RegionDefaults: Hashable, Sendable {
  public let distance: DistanceUnit
  public let volume: QuantityUnit
  public let currency: Currency
  private let prefersFuelPerDistance: Bool

  public init(locale: Locale) {
    (distance, volume) =
      switch locale.measurementSystem {
      case .us: (.miles, .usGallons)
      case .uk: (.miles, .liters)
      default: (.kilometers, .liters)
      }
    currency = Currency(locale.currency?.identifier ?? "USD")
    prefersFuelPerDistance = Self.regionsUsingFuelPerDistance.contains(locale.region?.identifier ?? "")
  }

  public func economy(for source: EnergySource) -> EconomyUnit {
    guard distance == .kilometers, prefersFuelPerDistance else {
      return .standard(for: source.dimension, distance: distance, volume: volume)
    }
    return switch source.dimension {
    case .volume: .litersPer100Km
    case .mass: .kgPer100Km
    case .energy: .kWhPer100Km
    }
  }

  /// Regions that say "6 litres per 100 km" and not "16 km per litre".
  private static let regionsUsingFuelPerDistance: Set<String> = [
    "AD", "AL", "AT", "AU", "BA", "BE", "BG", "BY", "CA", "CH", "CN", "CY", "CZ", "DE", "EE", "ES", "FI", "FR", "GR",
    "HR", "HU", "IE", "IS", "IT", "KZ", "LI", "LT", "LU", "LV", "MC", "MD", "ME", "MK", "MT", "NL", "NO", "NZ", "PL",
    "PT", "RO", "RS", "RU", "SE", "SI", "SK", "SM", "UA", "XK", "ZA",
  ]
}

extension Vehicle {
  /// What this vehicle's fuel is sold in.
  public func quantityUnit(for source: EnergySource) -> QuantityUnit {
    switch source.dimension {
    case .volume: volumeUnit
    case .mass: .kilograms
    case .energy: .kilowattHours
    }
  }

  public var energySources: [EnergySource] { [primaryEnergy] + (secondaryEnergy.map { [$0] } ?? []) }
}
