import CoreLocation
import MapKit
import VehicleCore

/// Pumps for fuel, chargers for electricity.
enum StationKind: Sendable {
  case pump, charger

  init(_ source: EnergySource) { self = source == .electric ? .charger : .pump }
}

/// One pump or charger from the map. It lives only as long as the screen: nothing but its name and ID is ever saved.
struct StationPlace: Identifiable, Sendable {
  let id: String
  let name: String
  let address: String
  let coordinate: CLLocationCoordinate2D
  /// Missing for the rare place that Apple Maps has no ID for. It can still be chosen by name.
  let placeID: String?
  /// Other IDs of the same place.
  let alternateIDs: Set<String>

  init(name: String, address: String, coordinate: CLLocationCoordinate2D, placeID: String?, alternateIDs: Set<String> = []) {
    id = placeID ?? "\(coordinate.latitude),\(coordinate.longitude) \(name)"
    (self.name, self.address, self.coordinate, self.placeID, self.alternateIDs) = (name, address, coordinate, placeID, alternateIDs)
  }

  var allIDs: Set<String> { alternateIDs.union(placeID.map { [$0] } ?? []) }
}

/// What a fill-up takes over from the map or from a typed name.
struct StationPick: Hashable, Sendable {
  let station: Station
  let kind: StationKind
  /// Known only while the form is open, to find what was paid here under an older ID. Never saved.
  var alternateIDs: Set<String> = []
}

enum StationSearchError: Error, Equatable { case offline, failed }

/// Finds places. The app asks Apple Maps; tests and screenshots use fixed ones.
@MainActor
protocol StationSearch: AnyObject {
  /// Starting a new search cancels the one before.
  func stations(_ kind: StationKind, in region: MKCoordinateRegion) async throws -> [StationPlace]
  /// Where a city, street or other place is. `nil` when there is no such place.
  func region(of query: String, near region: MKCoordinateRegion?) async throws -> MKCoordinateRegion?
  func openDirections(to place: StationPlace)
}

enum OwnerLocation: Sendable {
  case exact(CLLocationCoordinate2D)
  /// The owner allowed only the rough area.
  case approximate(CLLocationCoordinate2D)
  case refused
  /// Allowed, but the iPhone does not know where it is.
  case unavailable
}

/// Where the owner is, for as long as someone listens. The first listener makes iOS ask for permission.
@MainActor
protocol LocationSource {
  func updates() -> AsyncStream<OwnerLocation>
}

/// Makes the services new for every screen, so their results go when it closes.
struct StationServices {
  let search: @MainActor () -> any StationSearch
  let location: @MainActor () -> any LocationSource

  static let apple = StationServices { AppleStationSearch() } location: { PhoneLocation() }
}
