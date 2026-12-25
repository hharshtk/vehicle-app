import Foundation

/// Where someone filled up or charged: the name they see, and the place in Apple Maps if it was picked from the map.
public struct Station: Hashable, Sendable {
  public let name: String
  /// Nothing else about the place is stored. Apple's terms allow keeping this ID, but not coordinates or addresses.
  public let placeID: String?

  /// A link without a name would be invisible, so it needs one.
  public init(name: String, placeID: String? = nil) {
    self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    self.placeID = self.name.isEmpty || placeID?.isEmpty == true ? nil : placeID
  }

  /// The same place under the same name. Any other name is another place, so its link goes.
  public func renamed(_ name: String) -> Station {
    let new = Station(name: name)
    return new.name == self.name ? self : new
  }
}

extension EnergyEntry {
  public var place: Station {
    get { Station(name: station, placeID: stationPlaceID) }
    set { (station, stationPlaceID) = (newValue.name, newValue.placeID) }
  }
}

/// Every fill-up and charge at a place from the map, to find what the owner last paid there.
public struct StationVisits: Sendable {
  /// Prices only compare when all three are the same.
  public struct Fuel: Hashable, Sendable {
    public let source: EnergySource
    public let unit: QuantityUnit
    public let currency: Currency

    public init(source: EnergySource, unit: QuantityUnit, currency: Currency) {
      (self.source, self.unit, self.currency) = (source, unit, currency)
    }
  }

  /// Newest first, by the place ID they were saved with.
  private let fills: [String: [EnergyEntry]]

  public init(_ histories: [VehicleHistory] = []) {
    let linked = histories.flatMap(\.energyEntries).filter { !$0.isDeleted && $0.unitPrice > 0 && $0.stationPlaceID != nil }
    fills = Dictionary(grouping: linked) { $0.stationPlaceID ?? "" }.mapValues { $0.sorted { $0.moment.date > $1.moment.date } }
  }

  /// - Parameters:
  ///   - placeIDs: Every ID the map knows for this one place, the alternate ones included.
  ///   - date: Only fills before it count, so an old entry is not compared with a later one.
  ///   - id: The entry that is being edited.
  public func lastFill(at placeIDs: Set<String>, of fuel: Fuel, before date: Date = .distantFuture, excluding id: UUID? = nil) -> EnergyEntry? {
    placeIDs.compactMap { placeID in
      fills[placeID]?.first {
        $0.id != id && $0.moment.date < date
          && $0.source == fuel.source && $0.quantity.unit == fuel.unit && $0.total.currency == fuel.currency
      }
    }
    .max { $0.moment.date < $1.moment.date }
  }
}
