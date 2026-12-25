import DesignSystem
import MapKit
import Observation
import SwiftUI
import VehicleCore

/// The map and the list of pumps or chargers. Lives as long as its screen.
@MainActor @Observable
final class StationsModel {
  enum Phase: Equatable {
    /// Waiting for the first location.
    case locating
    case loading, ready, empty, offline, failed
    /// No location, and nothing searched yet.
    case start
    case noSuchPlace(String)
  }

  enum Access { case unknown, exact, approximate, refused, unavailable }
  enum SearchHere { case hidden, offered, tooFar }

  /// A place with everything its row says.
  struct Item: Identifiable {
    let place: StationPlace
    let distance: String?
    let lastPrice: String?
    var id: String { place.id }
  }

  /// Where the map should go. Each one is new, so the same place can be asked for twice.
  struct Move: Equatable {
    let id = UUID()
    let region: MKCoordinateRegion
    /// The map is not on screen yet, or goes somewhere else entirely.
    let isJump: Bool

    static func == (a: Move, b: Move) -> Bool { a.id == b.id }
  }

  let kind: StationKind
  private(set) var phase = Phase.locating
  private(set) var access = Access.unknown
  /// Nearest first.
  private(set) var items: [Item] = []
  private(set) var selectedID: String?
  private(set) var searchHere = SearchHere.hidden
  private(set) var move: Move?
  /// Goes up when the owner selects something, for the haptic.
  private(set) var selections = 0
  /// After a tap on a pin its row may be far down the list.
  private(set) var wasSelectedOnMap = false

  @ObservationIgnored private let fuel: StationVisits.Fuel
  @ObservationIgnored private let visits: StationVisits
  @ObservationIgnored private let unit: DistanceUnit
  @ObservationIgnored private let format: Format
  @ObservationIgnored private let today: CalendarDate
  /// The station of the fill-up being typed. It starts selected when it is on the map.
  @ObservationIgnored private let current: Station?
  /// The entry being typed: only prices from before it count.
  @ObservationIgnored private let entry: (id: UUID?, date: Date)
  @ObservationIgnored private let search: any StationSearch
  @ObservationIgnored private let location: any LocationSource

  @ObservationIgnored private var places: [StationPlace] = []
  @ObservationIgnored private var owner: CLLocationCoordinate2D?
  @ObservationIgnored private var visible: MKCoordinateRegion?
  @ObservationIgnored private var searched: MKCoordinateRegion?
  @ObservationIgnored private var lastQuery: String?
  @ObservationIgnored private var running: Task<Void, Never>?

  init(
    _ kind: StationKind, fuel: StationVisits.Fuel, vehicle: Vehicle, current: Station? = nil, entry: (id: UUID?, date: Date) = (nil, .distantFuture),
    garage: GarageModel
  ) {
    (self.kind, self.fuel, self.current, self.entry) = (kind, fuel, current, entry)
    visits = garage.garage.visits
    unit = vehicle.distanceUnit
    format = garage.format
    today = garage.context.today
    search = garage.stations.search()
    location = garage.stations.location()
  }

  // MARK: Location

  /// Runs while the screen is open. Ending it ends the use of the location too.
  func followLocation() async {
    for await update in location.updates() {
      switch update {
      case .exact(let coordinate): arrive(at: coordinate, .exact)
      case .approximate(let coordinate): arrive(at: coordinate, .approximate)
      case .refused: noLocation(.refused)
      case .unavailable: if owner == nil { noLocation(.unavailable) }
      }
    }
  }

  func stop() {
    running?.cancel()
    running = nil
  }

  private func arrive(at coordinate: CLLocationCoordinate2D, _ access: Access) {
    let moved = owner.map { meters($0, coordinate) } ?? .infinity
    guard moved > 50 || access != self.access else { return }
    self.access = access
    owner = coordinate
    if searched == nil, running == nil { searchAroundOwner() } else { update() }
  }

  private func noLocation(_ access: Access) {
    self.access = access
    owner = nil
    if searched == nil, running == nil { phase = .start } else { update() }
  }

  private func searchAroundOwner() {
    guard let owner else { return }
    let near = Self.region(owner, meters: access == .approximate ? 12_000 : 6_000)
    move = Move(region: near, isJump: true)
    run { [self] in
      await find(in: near)
      frame(owner, shown: near)
      // Out of town the next pump can be far away, so look further once.
      guard phase == .empty, !Task.isCancelled else { return }
      await find(in: Self.region(owner, meters: 40_000))
      frame(owner, shown: near)
    }
  }

  /// The button on the map.
  func showOwner() {
    guard let owner else { return }
    move = Move(region: Self.region(owner, meters: 6_000), isJump: false)
  }

  var knowsOwner: Bool { access == .exact || access == .approximate }

  // MARK: Searching

  func searchVisibleArea() {
    guard let visible else { return }
    run { [self] in await find(in: visible) }
  }

  func searchPlace(_ query: String) {
    let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !query.isEmpty else { return }
    run { [self] in
      lastQuery = query
      show(.loading)
      do {
        let found = try await search.region(of: query, near: visible ?? owner.map { Self.region($0, meters: 6_000) })
        try Task.checkCancellation()
        guard let found else { return show(.noSuchPlace(query)) }
        // A country is too large to search, and a single address too small.
        let height = min(max(found.span.latitudeDelta * 111_000, 5_000), 15_000)
        let region = Self.region(found.center, meters: height)
        move = Move(region: region, isJump: true)
        lastQuery = nil
        await find(in: region)
        frame(found.center, shown: region)
      } catch { fail(error) }
    }
  }

  func tryAgain() {
    if let lastQuery { return searchPlace(lastQuery) }
    if let searched { run { [self] in await find(in: searched) } } else { searchAroundOwner() }
  }

  private func run(_ work: @escaping () async -> Void) {
    running?.cancel()
    lastQuery = nil
    searchHere = .hidden
    running = Task {
      await work()
      if !Task.isCancelled { running = nil }
    }
  }

  private func find(in region: MKCoordinateRegion) async {
    searched = region
    show(.loading)
    do {
      let found = try await search.stations(kind, in: region)
      try Task.checkCancellation()
      places = found
      update()
      if selectedID.map({ id in !found.contains { $0.id == id } }) ?? true { selectedID = found.first(where: isCurrent)?.id }
      show(found.isEmpty ? .empty : .ready)
      #if DEBUG
        // Once the map is there, as a finger would.
        if let name = UserDefaults.standard.string(forKey: "select") {
          Task {
            try? await Task.sleep(for: .seconds(1))
            select(items.first { $0.place.name.hasPrefix(name) }?.id, onMap: true)
          }
        }
      #endif
    } catch { fail(error) }
  }

  private func isCurrent(_ place: StationPlace) -> Bool { current?.placeID.map(place.allIDs.contains) ?? false }

  private func fail(_ error: any Error) {
    guard !(error is CancellationError), !Task.isCancelled else { return }
    show((error as? StationSearchError) == .offline ? .offline : .failed)
  }

  private func show(_ phase: Phase) {
    self.phase = phase
    switch phase {
    case .ready: announce(kind.count(items.count))
    case .empty: announce(kind.noneTitle)
    case .offline, .failed, .noSuchPlace:
      (places, items, selectedID) = ([], [], nil)
      announce(phase == .offline ? StationKind.offlineTitle : phase == .failed ? kind.failedTitle : StationKind.noSuchPlace(lastQuery ?? ""))
    case .locating, .loading, .start: break
    }
  }

  private func announce(_ text: String) { AccessibilityNotification.Announcement(text).post() }

  // MARK: The map

  /// - Parameter byOwner: The owner moved the map, not the app.
  func mapSettled(at region: MKCoordinateRegion, byOwner: Bool) {
    visible = region
    guard byOwner, phase != .loading else { return }
    if region.span.latitudeDelta * 111_000 > Self.largestSearch {
      searchHere = .tooFar
    } else {
      searchHere = searched.map { Self.isElsewhere(region, than: $0) } ?? true ? .offered : .hidden
    }
  }

  /// Half a degree of map holds more pumps than Apple Maps returns.
  static let largestSearch = 60_000.0

  static func isElsewhere(_ region: MKCoordinateRegion, than old: MKCoordinateRegion) -> Bool {
    let x = abs(region.center.longitude - old.center.longitude) / max(old.span.longitudeDelta, 0.0001)
    let y = abs(region.center.latitude - old.center.latitude) / max(old.span.latitudeDelta, 0.0001)
    let zoom = region.span.latitudeDelta / max(old.span.latitudeDelta, 0.0001)
    return max(x, y) > 0.3 || zoom > 1.5 || zoom < 0.4
  }

  func select(_ id: String?, onMap: Bool) {
    guard id != selectedID else { return }
    selectedID = id
    guard let id, let place = places.first(where: { $0.id == id }) else { return }
    selections += 1
    wasSelectedOnMap = onMap
    let span = visible?.span ?? Self.region(place.coordinate, meters: 6_000).span
    move = Move(region: MKCoordinateRegion(center: place.coordinate, span: span), isJump: false)
  }

  var selected: StationPlace? { items.first { $0.id == selectedID }?.place }

  var pick: StationPick? {
    selected.map { StationPick(station: Station(name: $0.name, placeID: $0.placeID), kind: kind, alternateIDs: $0.allIDs) }
  }

  func openDirections() { if let selected { search.openDirections(to: selected) } }

  // MARK: Rows

  private func update() {
    guard let center = owner ?? searched?.center else { return }
    items = places.map { ($0, meters($0.coordinate, center)) }.sorted { $0.1 < $1.1 }.map { place, meters in
      Item(
        place: place, distance: owner == nil ? nil : format.nearby(meters: meters, in: unit, isRough: access == .approximate),
        lastPrice: visits.lastFill(at: place.allIDs, of: fuel, before: entry.date, excluding: entry.id).map { format.paid($0, today: today) })
    }
  }

  // MARK: Geometry

  private static func region(_ center: CLLocationCoordinate2D, meters: Double) -> MKCoordinateRegion {
    MKCoordinateRegion(center: center, latitudinalMeters: meters, longitudinalMeters: meters)
  }

  private func meters(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
    CLLocation(latitude: a.latitude, longitude: a.longitude).distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
  }

  /// Shows the nearest places and the selected one, with some air at the edges, when the map is much too wide or too close for them.
  private func frame(_ center: CLLocationCoordinate2D, shown: MKCoordinateRegion) {
    guard phase == .ready, !Task.isCancelled else { return }
    let nearest = places.map { meters($0.coordinate, center) }.sorted().prefix(8).last ?? 0
    let chosen = selected.map { meters($0.coordinate, center) } ?? 0
    let height = max(1_500, max(nearest, chosen) * 2.5)
    guard !(0.7...1).contains(height / (shown.span.latitudeDelta * 111_000)) else { return }
    move = Move(region: Self.region(center, meters: height), isJump: false)
  }
}

extension Format {
  /// "1.2 km", or "about 1 km" when the owner's own place is only roughly known.
  func nearby(meters: Double, in unit: DistanceUnit, isRough: Bool) -> String {
    let value = unit.from(kilometers: Decimal(Int(meters)) / 1_000)
    if isRough { return String(localized: "about \(number(max(value.rounded(0), 1)))\u{00A0}\(unit.symbol)", comment: "A distance, such as about 2 km") }
    return number(max(value, Decimal(1) / 10), value < 10 ? 1...1 : 0...0) + "\u{00A0}" + unit.symbol
  }

  /// "₹104.50/L on 12 Dec"
  func paid(_ entry: EnergyEntry, today: CalendarDate) -> String {
    let price = unitPrice(entry.unitPrice, entry.total.currency, per: entry.quantity.unit.symbol)
    return String(localized: "\(price) on \(day(entry.moment.localDate, today: today))", comment: "A price and a day, such as ₹104.50/L on 12 Dec")
  }
}
