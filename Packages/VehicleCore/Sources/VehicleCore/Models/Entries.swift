import Foundation

/// A reading typed on its own, or the day the odometer itself was replaced.
///
/// Readings on fuel entries and expenses stay there. `OdometerTimeline` joins them all.
public struct OdometerReading: VehicleRecord {
  public enum Kind: Hashable, Sendable {
    case manual(Distance)
    case replacement(oldFinal: Distance, newStart: Distance)
  }

  public var id: UUID
  public var vehicleID: UUID
  public var moment: Moment
  public var kind: Kind
  public var stamp: Stamp

  public init(id: UUID = UUID(), vehicleID: UUID, moment: Moment, kind: Kind, stamp: Stamp = .unsaved) {
    self.id = id
    self.vehicleID = vehicleID
    self.moment = moment
    self.kind = kind
    self.stamp = stamp
  }
}

/// Written as `{"reading": …}` or `{"oldFinal": …, "newStart": …}`.
extension OdometerReading.Kind: Codable {
  private enum Key: CodingKey { case reading, oldFinal, newStart }

  public init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: Key.self)
    if let reading = try values.decodeIfPresent(Distance.self, forKey: .reading) {
      self = .manual(reading)
    } else {
      self = .replacement(
        oldFinal: try values.decode(Distance.self, forKey: .oldFinal), newStart: try values.decode(Distance.self, forKey: .newStart))
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var values = encoder.container(keyedBy: Key.self)
    switch self {
    case .manual(let reading): try values.encode(reading, forKey: .reading)
    case .replacement(let oldFinal, let newStart):
      try values.encode(oldFinal, forKey: .oldFinal)
      try values.encode(newStart, forKey: .newStart)
    }
  }
}

/// A fill-up or a charge.
public struct EnergyEntry: VehicleRecord {
  public var id: UUID
  public var vehicleID: UUID
  public var moment: Moment
  public var odometer: Distance
  public var source: EnergySource
  public var quantity: Quantity
  /// Price of one `quantity.unit`, in the currency of `total`.
  public var unitPrice: Decimal
  public var total: Money
  public var calculatedField: FillCalculator.Field?
  /// Full tank. For electric vehicles: charged to the owner's usual level.
  public var isFull: Bool
  public var missedPrevious: Bool
  /// The name of the pump or charger.
  public var station: String
  /// The place in Apple Maps, if the station was picked from the map. Files from before version 2 do not have it.
  public var stationPlaceID: String?
  public var note: String
  public var stamp: Stamp

  public init(
    id: UUID = UUID(), vehicleID: UUID, moment: Moment, odometer: Distance, source: EnergySource, quantity: Quantity,
    unitPrice: Decimal, total: Money, calculatedField: FillCalculator.Field? = nil, isFull: Bool = true,
    missedPrevious: Bool = false, station: String = "", stationPlaceID: String? = nil, note: String = "", stamp: Stamp = .unsaved
  ) {
    self.id = id
    self.vehicleID = vehicleID
    self.moment = moment
    self.odometer = odometer
    self.source = source
    self.quantity = quantity
    self.unitPrice = unitPrice
    self.total = total
    self.calculatedField = calculatedField
    self.isFull = isFull
    self.missedPrevious = missedPrevious
    self.station = station
    self.stationPlaceID = stationPlaceID
    self.note = note
    self.stamp = stamp
  }
}

public enum ExpenseCategory: Hashable, Sendable {
  case service, repair, accessories, insurance, tax, tolls, parking, fines, cleaning
  case custom(UUID)
}

extension ExpenseCategory: RawRepresentable, Codable {
  private static let named: [String: ExpenseCategory] = [
    "service": .service, "repair": .repair, "accessories": .accessories, "insurance": .insurance, "tax": .tax,
    "tolls": .tolls, "parking": .parking, "fines": .fines, "cleaning": .cleaning,
  ]

  public init?(rawValue: String) {
    if let named = Self.named[rawValue] {
      self = named
    } else if rawValue.hasPrefix("custom:"), let id = UUID(uuidString: String(rawValue.dropFirst(7))) {
      self = .custom(id)
    } else {
      return nil
    }
  }

  public var rawValue: String {
    if case .custom(let id) = self { return "custom:\(id.uuidString.lowercased())" }
    return String(describing: self)
  }
}

/// A kind of expense the owner added. Expenses point to it with `ExpenseCategory.custom`.
public struct CustomCategory: VehicleRecord {
  public static let defaultSymbol = "tag.fill"

  public var id: UUID
  public var name: String
  /// Name of an SF Symbol.
  public var symbol: String
  public var stamp: Stamp

  public init(id: UUID = UUID(), name: String, symbol: String = defaultSymbol, stamp: Stamp = .unsaved) {
    self.id = id
    self.name = name
    self.symbol = symbol
    self.stamp = stamp
  }
}

public struct Expense: VehicleRecord {
  public var id: UUID
  public var vehicleID: UUID
  public var moment: Moment
  public var category: ExpenseCategory
  public var title: String
  public var vendor: String
  public var amount: Money
  public var odometer: Distance?
  public var warrantyEnds: CalendarDate?
  public var note: String
  public var stamp: Stamp

  public init(
    id: UUID = UUID(), vehicleID: UUID, moment: Moment, category: ExpenseCategory, title: String, vendor: String = "",
    amount: Money, odometer: Distance? = nil, warrantyEnds: CalendarDate? = nil, note: String = "",
    stamp: Stamp = .unsaved
  ) {
    self.id = id
    self.vehicleID = vehicleID
    self.moment = moment
    self.category = category
    self.title = title
    self.vendor = vendor
    self.amount = amount
    self.odometer = odometer
    self.warrantyEnds = warrantyEnds
    self.note = note
    self.stamp = stamp
  }
}
