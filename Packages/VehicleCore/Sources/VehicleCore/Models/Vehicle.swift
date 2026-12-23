import Foundation

/// When a record was made, changed and deleted. The database fills this in when it saves.
public struct Stamp: Hashable, Codable, Sendable {
  public var createdAt: Date
  public var updatedAt: Date
  public var deletedAt: Date?

  public init(createdAt: Date, updatedAt: Date, deletedAt: Date? = nil) {
    self.createdAt = createdAt
    self.updatedAt = updatedAt
    self.deletedAt = deletedAt
  }

  /// A record that has not been saved yet.
  public static let unsaved = Stamp(createdAt: Date(timeIntervalSince1970: 0), updatedAt: Date(timeIntervalSince1970: 0))

  public var isUnsaved: Bool { createdAt == Self.unsaved.createdAt }
}

/// What every stored record has in common.
public protocol VehicleRecord: Identifiable, Hashable, Codable, Sendable where ID == UUID {
  var id: UUID { get }
  var stamp: Stamp { get set }
}

extension VehicleRecord {
  public var isDeleted: Bool { stamp.deletedAt != nil }
}

/// Shapes, not real models. Electric is an energy source, not a shape.
public enum BodyType: String, Codable, CaseIterable, Sendable {
  case hatchback, sedan, suv, pickup, van, motorcycle, scooter

  public var isTwoWheeler: Bool { self == .motorcycle || self == .scooter }
}

public enum EnergySource: String, Codable, CaseIterable, Sendable {
  case petrol, diesel, cng, lpg, electric

  public var dimension: EnergyDimension {
    switch self {
    case .petrol, .diesel, .lpg: .volume
    case .cng: .mass
    case .electric: .energy
    }
  }
}

public struct Vehicle: VehicleRecord {
  public var id: UUID
  public var name: String
  public var bodyType: BodyType
  public var make: String
  public var model: String
  public var year: Int?
  public var registration: String
  /// `#RRGGBB`. The app's accent colour comes from this.
  public var paintHex: String
  public var primaryEnergy: EnergySource
  public var secondaryEnergy: EnergySource?
  /// A hybrid without a plug has one energy source, so this is only a label.
  public var isHybrid: Bool
  public var primaryCapacity: Quantity?
  public var secondaryCapacity: Quantity?
  public var startingOdometer: Distance
  public var startedAt: Moment
  public var expectedMonthlyDistance: Distance?
  public var distanceUnit: DistanceUnit
  public var volumeUnit: QuantityUnit
  public var economyUnit: EconomyUnit
  public var currency: Currency
  public var bodyModelID: String?
  public var archivedAt: Date?
  public var stamp: Stamp

  public init(
    id: UUID = UUID(), name: String, bodyType: BodyType, make: String = "", model: String = "", year: Int? = nil,
    registration: String = "", paintHex: String, primaryEnergy: EnergySource, secondaryEnergy: EnergySource? = nil,
    isHybrid: Bool = false, primaryCapacity: Quantity? = nil, secondaryCapacity: Quantity? = nil,
    startingOdometer: Distance, startedAt: Moment, expectedMonthlyDistance: Distance? = nil,
    distanceUnit: DistanceUnit = .kilometers, volumeUnit: QuantityUnit = .liters, economyUnit: EconomyUnit? = nil,
    currency: Currency, bodyModelID: String? = nil, archivedAt: Date? = nil, stamp: Stamp = .unsaved
  ) {
    self.id = id
    self.name = name
    self.bodyType = bodyType
    self.make = make
    self.model = model
    self.year = year
    self.registration = registration
    self.paintHex = paintHex
    self.primaryEnergy = primaryEnergy
    self.secondaryEnergy = secondaryEnergy
    self.isHybrid = isHybrid
    self.primaryCapacity = primaryCapacity
    self.secondaryCapacity = secondaryCapacity
    self.startingOdometer = startingOdometer
    self.startedAt = startedAt
    self.expectedMonthlyDistance = expectedMonthlyDistance
    self.distanceUnit = distanceUnit
    self.volumeUnit = volumeUnit
    self.economyUnit =
      economyUnit ?? .standard(for: primaryEnergy.dimension, distance: distanceUnit, volume: volumeUnit)
    self.currency = currency
    self.bodyModelID = bodyModelID
    self.archivedAt = archivedAt
    self.stamp = stamp
  }
}
