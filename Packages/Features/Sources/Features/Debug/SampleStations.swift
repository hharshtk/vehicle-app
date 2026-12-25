#if DEBUG
import CoreLocation
import MapKit

/// Fixed pumps for tests and screenshots, so nothing depends on the network or on where the Mac is.
///
/// `-pumps none`, `offline`, `slow` and `long` show those states, and `live` asks Apple Maps. `-location refused`,
/// `approximate` and `unavailable` do the same for the location, and `live` asks iOS.
@MainActor
final class SampleStationSearch: StationSearch {
  enum Mode: String { case usual, none, offline, slow, long }

  nonisolated static let home = CLLocationCoordinate2D(latitude: 12.9716, longitude: 77.5946)
  private let mode: Mode
  private(set) var directions: [String] = []

  init(_ mode: Mode = .usual) { self.mode = mode }

  func stations(_ kind: StationKind, in region: MKCoordinateRegion) async throws -> [StationPlace] {
    if mode == .slow { try await Task.sleep(for: .seconds(60)) }
    if mode == .offline { throw StationSearchError.offline }
    guard mode != .none else { return [] }
    let places = kind == .charger ? Self.chargers : mode == .long ? Self.long : Self.pumps
    return places.filter {
      abs($0.coordinate.latitude - region.center.latitude) <= region.span.latitudeDelta / 2
        && abs($0.coordinate.longitude - region.center.longitude) <= region.span.longitudeDelta / 2
    }
  }

  func region(of query: String, near region: MKCoordinateRegion?) async throws -> MKCoordinateRegion? {
    if mode == .offline { throw StationSearchError.offline }
    guard query.localizedStandardContains("park") else { return nil }
    return MKCoordinateRegion(center: Self.home, latitudinalMeters: 500, longitudinalMeters: 500)
  }

  func openDirections(to place: StationPlace) { directions.append(place.name) }

  private static func place(_ name: String, _ address: String, north: Double, east: Double, id: String?, alternates: Set<String> = []) -> StationPlace {
    StationPlace(
      name: name, address: address, coordinate: .init(latitude: home.latitude + north / 111, longitude: home.longitude + east / 108.2),
      placeID: id, alternateIDs: alternates)
  }

  static let pumps = [
    place("Hill Stop", "8 Hill Street", north: 1.5, east: -1.1, id: "sample-hill"),
    // The sample garage knows this one under an older ID.
    place("Lake Road Fuels", "214 Lake Road", north: -0.5, east: 0.6, id: "sample-lake-new", alternates: ["sample-lake"]),
    place("Ring Road Fuels", "Ring Road, Exit 4", north: 0.4, east: 2.2, id: "sample-ring"),
    place("Old Mill Service Station", "31 Mill Lane", north: -1.7, east: -0.7, id: "sample-mill"),
    place("Station Square Pump", "2 Station Square", north: 0.7, east: 0.4, id: "sample-square"),
    place("Garden Gate Fuels", "77 Garden Avenue", north: -1.4, east: 1.6, id: nil),
    place("Northern Cross", "Airport Road", north: 7, east: 1, id: "sample-north"),
  ]

  static let chargers = [
    place("Mall charger", "Level B1, Central Mall", north: 0.5, east: -0.4, id: "sample-mall"),
    place("Library Chargers", "15 Library Road", north: -0.9, east: 0.9, id: "sample-library"),
    place("Riverside Fast Charge", "Riverside Car Park", north: 1.6, east: 1.2, id: "sample-river"),
  ]

  static let long = [
    place(
      "Shri Venkateshwara Highway Services and Family Restaurant Petrol Station", "Survey No. 114/2, Old Madras Road Junction, Opposite the Government Higher Primary School",
      north: 0.5, east: 0.4, id: "sample-long")
  ] + pumps.prefix(3)
}

struct SampleLocation: LocationSource {
  enum Mode: String { case exact, approximate, refused, unavailable }

  var mode = Mode.exact

  func updates() -> AsyncStream<OwnerLocation> {
    AsyncStream { continuation in
      switch mode {
      case .exact: continuation.yield(.exact(SampleStationSearch.home))
      case .approximate: continuation.yield(.approximate(SampleStationSearch.home))
      case .refused: continuation.yield(.refused)
      case .unavailable: continuation.yield(.unavailable)
      }
    }
  }
}

extension StationServices {
  static func sample(_ search: SampleStationSearch.Mode = .usual, _ location: SampleLocation.Mode = .exact) -> StationServices {
    StationServices { SampleStationSearch(search) } location: { SampleLocation(mode: location) }
  }

  static var fromLaunchArguments: StationServices {
    let arguments = UserDefaults.standard
    if arguments.string(forKey: "pumps") == "live" { return .apple }
    if arguments.string(forKey: "location") == "live" { return StationServices { SampleStationSearch() } location: { PhoneLocation() } }
    return .sample(
      arguments.string(forKey: "pumps").flatMap(SampleStationSearch.Mode.init) ?? .usual,
      arguments.string(forKey: "location").flatMap(SampleLocation.Mode.init) ?? .exact)
  }
}
#endif
