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
  enum SearchHere { case hidden, offered, searching, tooFar }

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
  /// The ones to draw: without those that would lie on top of another at this zoom.
  private(set) var pins: [Item] = []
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
  /// The owner moved the map before the answer came. It is theirs from then on.
  @ObservationIgnored private var movedWhileLoading = false
  @ObservationIgnored private var retry: (() -> Void)?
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
    // More than the map shows at first, so there is something to see when the owner zooms out a little.
    let near = Self.region(owner, meters: 12_000), shown = access == .approximate ? near : Self.region(owner, meters: 6_000)
    move = Move(region: shown, isJump: true)
    run { [self] in
      // With only a pump or two nearby, the next ones can be far away.
      await find(in: [near, Self.region(owner, meters: 40_000)])
      frame(owner, shown: shown)
    } again: { [weak self] in self?.searchAroundOwner() }
  }

  /// The button on the map.
  func showOwner() {
    guard let owner else { return }
    move = Move(region: Self.region(owner, meters: 6_000), isJump: false)
  }

  var knowsOwner: Bool { access == .exact || access == .approximate }

  // MARK: Searching

  func searchVisibleArea() { if let visible { search(visible) } }

  private func search(_ region: MKCoordinateRegion) {
    run { [self] in await find(in: [region]) } again: { [weak self] in self?.search(region) }
  }

  func searchPlace(_ query: String) {
    let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !query.isEmpty else { return }
    run { [self] in
      show(.loading)
      do {
        let found = try await search.region(of: query, near: visible ?? owner.map { Self.region($0, meters: 6_000) })
        try Task.checkCancellation()
        guard let found else { return show(.noSuchPlace(query)) }
        // A country is too large to search, and a single address too small.
        let height = min(max(found.span.latitudeDelta * 111_000, 5_000), 15_000)
        let region = Self.region(found.center, meters: height)
        move = Move(region: region, isJump: true)
        movedWhileLoading = false
        await find(in: [region])
        frame(found.center, shown: region)
      } catch { fail(error) }
    } again: { [weak self] in self?.searchPlace(query) }
  }

  func tryAgain() { retry?() }

  private func run(_ work: @escaping () async -> Void, again: (() -> Void)?) {
    running?.cancel()
    if let again { retry = again }
    (searchHere, movedWhileLoading) = (.hidden, false)
    running = Task {
      await work()
      guard !Task.isCancelled else { return }
      running = nil
      if movedWhileLoading, let visible { mapSettled(at: visible, byOwner: true) }
    }
  }

  /// Fewer than this are not much of a choice.
  private static let enough = 5

  /// Looks in the next, larger region only while there is not enough.
  private func find(in regions: [MKCoordinateRegion]) async {
    show(.loading)
    var found: [StationPlace] = []
    do {
      for (index, region) in regions.enumerated() where found.count < Self.enough {
        if index == 0 { searched = region }
        do {
          found = Self.joined(found, try await search.stations(kind, in: region))
          searched = region
        } catch {
          // What was found nearby is still good.
          guard !found.isEmpty, !(error is CancellationError) else { throw error }
        }
        try Task.checkCancellation()
      }
      places = found
      update()
      if selectedID.map({ id in !found.contains { $0.id == id } }) ?? true { selectedID = found.first(where: isCurrent)?.id }
      update()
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

  /// The owner zoomed out: what comes into view joins what is there, and the list and the map stay as they are.
  private func widen(to region: MKCoordinateRegion) {
    run({ [self] in
      do {
        let found = try await search.stations(kind, in: region)
        try Task.checkCancellation()
        (places, searched, searchHere) = (Self.joined(places, found), region, .hidden)
        update()
        if selectedID == nil { selectedID = places.first(where: isCurrent)?.id }
        if !places.isEmpty { show(.ready) }
      } catch {
        // Not worth a message: the button is there to try again.
        if !Task.isCancelled { searchHere = .offered }
      }
    }, again: nil)
    searchHere = .searching
  }

  private static func joined(_ old: [StationPlace], _ new: [StationPlace]) -> [StationPlace] {
    let known = Set(old.map(\.id))
    return old + new.filter { !known.contains($0.id) }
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
      (places, items, pins, selectedID) = ([], [], [], nil)
      if case .noSuchPlace(let query) = phase { announce(StationKind.noSuchPlace(query)) } else { announce(phase == .offline ? StationKind.offlineTitle : kind.failedTitle) }
    case .locating, .loading, .start: break
    }
  }

  private func announce(_ text: String) { AccessibilityNotification.Announcement(text).post() }

  // MARK: The map

  /// - Parameter byOwner: The owner moved the map, not the app.
  func mapSettled(at region: MKCoordinateRegion, byOwner: Bool) {
    visible = region
    thinPins()
    guard byOwner else { return }
    guard running == nil || searchHere == .searching else { return movedWhileLoading = true }
    let isWider = searched.map { region.span.latitudeDelta > $0.span.latitudeDelta * 1.2 } ?? false
    if region.span.latitudeDelta * 111_000 > Self.largestSearch {
      if searchHere == .searching { running?.cancel(); running = nil }
      searchHere = .tooFar
    } else if isWider, [.ready, .empty].contains(phase) {
      widen(to: region)
    } else if searchHere == .searching {
      return movedWhileLoading = true
    } else {
      searchHere = searched.map { Self.isElsewhere(region, than: $0) } ?? true ? .offered : .hidden
    }
  }

  /// Apple Maps answers with the nearest ones, so beyond this it would leave out most of what is there.
  static let largestSearch = 60_000.0

  /// Well outside the searched area, or more than a whole screen away from its middle.
  static func isElsewhere(_ region: MKCoordinateRegion, than old: MKCoordinateRegion) -> Bool {
    func moved(_ a: Double, _ b: Double, _ now: Double, _ then: Double) -> Bool { abs(a - b) > min(then * 0.3, max(now, 0.0001)) }
    return moved(region.center.longitude, old.center.longitude, region.span.longitudeDelta, old.span.longitudeDelta)
      || moved(region.center.latitude, old.center.latitude, region.span.latitudeDelta, old.span.latitudeDelta)
  }

  /// Nearest first, and always the chosen one.
  private func thinPins() {
    guard let span = visible?.span else { return pins = items }
    let gap = (span.latitudeDelta / 18, span.longitudeDelta / 18)
    var shown: [Item] = []
    for item in items.filter({ $0.id == selectedID }) + items.filter({ $0.id != selectedID }) {
      let here = item.place.coordinate
      let isCovered = shown.contains { abs($0.place.coordinate.latitude - here.latitude) < gap.0 && abs($0.place.coordinate.longitude - here.longitude) < gap.1 }
      if !isCovered { shown.append(item) }
    }
    if shown.map(\.id) != pins.map(\.id) { pins = shown }
  }

  func select(_ id: String?, onMap: Bool) {
    guard id != selectedID else { return }
    selectedID = id
    thinPins()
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
    thinPins()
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
    guard phase == .ready, !movedWhileLoading, !Task.isCancelled else { return }
    let nearest = places.map { meters($0.coordinate, center) }.sorted().prefix(6).last ?? 0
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
