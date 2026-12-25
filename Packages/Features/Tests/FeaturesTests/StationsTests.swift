import CoreLocation
import Foundation
import MapKit
import Testing
import VehicleCore
@testable import Features

private let home = SampleStationSearch.home

/// Answers only when the test says so.
@MainActor
private final class HeldSearch: StationSearch {
  private(set) var asked: [MKCoordinateRegion] = []
  private var waiting: [CheckedContinuation<[StationPlace], any Error>] = []

  func stations(_ kind: StationKind, in region: MKCoordinateRegion) async throws -> [StationPlace] {
    asked.append(region)
    return try await withCheckedThrowingContinuation { waiting.append($0) }
  }

  func region(of query: String, near region: MKCoordinateRegion?) async throws -> MKCoordinateRegion? { nil }
  func openDirections(to place: StationPlace) {}
  /// - Parameter north: Kilometres between one place and the next.
  func answer(_ index: Int, _ names: [String], north: Double = 0) {
    waiting[index].resume(returning: names.enumerated().map { number, name in
      let coordinate = CLLocationCoordinate2D(latitude: home.latitude + Double(number) * north / 111, longitude: home.longitude)
      return StationPlace(name: name, address: "", coordinate: coordinate, placeID: name)
    })
  }

  func fail(_ index: Int, _ error: any Error) { waiting[index].resume(throwing: error) }
}

private let five = ["A", "B", "C", "D", "E"]

/// A location the test moves.
private struct GivenLocation: LocationSource {
  let stream: AsyncStream<OwnerLocation>
  func updates() -> AsyncStream<OwnerLocation> { stream }
}

@MainActor
private func wait(_ passes: () -> Bool) async {
  for _ in 0..<500 where !passes() { try? await Task.sleep(for: .milliseconds(5)) }
}

@MainActor
struct StationsModelTests {
  private let car = Example.car()

  private func fill(_ day: String, at placeID: String?, price: Decimal = 104) -> EnergyEntry {
    var entry = Example.fill(car, day, km: 10_400, liters: 30, price: price, station: "Lake Road Fuels")
    entry.stationPlaceID = placeID
    return entry
  }

  private func make(
    _ records: [EnergyEntry] = [], kind: StationKind = .pump, current: Station? = nil, vehicle: Vehicle? = nil, services: StationServices = .sample()
  ) async throws -> StationsModel {
    let vehicle = vehicle ?? car
    let garage = try await Example.model([vehicle] + records, stations: services)
    let snapshot = try #require(garage.current)
    return StationsModel(kind, fuel: snapshot.fuel(for: kind), vehicle: vehicle, current: current, garage: garage)
  }

  /// Follows the location until the first search is over.
  private func open(_ model: StationsModel) async -> Task<Void, Never> {
    let following = Task { await model.followLocation() }
    await wait { ![.locating, .loading].contains(model.phase) }
    return following
  }

  @Test func theNearestPumpComesFirstWithItsDistanceAndLastPrice() async throws {
    let model = try await make([fill("2026-12-12", at: "sample-lake", price: Decimal(string: "104.5")!), fill("2026-11-02", at: "sample-lake")])
    let following = await open(model)
    defer { following.cancel() }
    #expect(model.phase == .ready)
    #expect(model.items.prefix(3).map(\.place.name) == ["Lake Road Fuels", "Station Square Pump", "Old Mill Service Station"])
    #expect(model.items[0].distance == "0.8\u{00A0}km")
    // Saved under an older ID of the same place.
    #expect(model.items[0].lastPrice == "₹104.50/L on 12 Dec")
    #expect(model.items[1].lastPrice == nil)
    #expect(model.selectedID == nil)
    #expect(model.searchHere == .hidden)
  }

  /// In a city Apple Maps returns only the nearest ones, which would be a pile of pins in the middle.
  @Test func theMapClosesInOnManyPumpsNearby() async throws {
    let search = HeldSearch()
    let model = try await make(services: StationServices { search } location: { SampleLocation() })
    let following = Task { await model.followLocation() }
    defer { following.cancel() }
    await wait { search.asked.count == 1 }
    let first = try #require(model.move)
    search.answer(0, five)
    await wait { model.phase == .ready && model.move != first }
    let second = try #require(model.move)
    #expect(second.region.span.latitudeDelta < first.region.span.latitudeDelta / 2)
    #expect(!second.isJump)
    #expect(model.searchHere == .hidden)
  }

  @Test func theMapStaysWhenThePumpsFillIt() async throws {
    let model = try await make()
    let following = await open(model)
    defer { following.cancel() }
    let move = try #require(model.move)
    try await Task.sleep(for: .milliseconds(50))
    #expect(model.move == move && move.isJump)
  }

  @Test func distancesUseTheUnitOfTheVehicle() async throws {
    var miles = car
    miles.distanceUnit = .miles
    let model = try await make(vehicle: miles)
    let following = await open(model)
    defer { following.cancel() }
    #expect(model.items[0].distance == "0.5\u{00A0}mi")
  }

  @Test func anElectricVehicleGetsChargers() async throws {
    let model = try await make(kind: .charger)
    let following = await open(model)
    defer { following.cancel() }
    #expect(model.items.map(\.place.name).contains("Mall charger"))
    #expect(!model.items.map(\.place.name).contains("Hill Stop"))
    #expect(model.kind.goThere == "Charge here")
  }

  @Test func aRefusedLocationLeavesTheSearch() async throws {
    let model = try await make(services: .sample(.usual, .refused))
    let following = await open(model)
    defer { following.cancel() }
    #expect(model.phase == .start)
    #expect(model.access == .refused)
    #expect(model.move == nil)
    #expect(!model.knowsOwner)

    model.searchPlace("Cubbon Park")
    await wait { model.phase == .ready }
    #expect(!model.items.isEmpty)
    #expect(model.items.allSatisfy { $0.distance == nil })

    model.searchPlace("Nowhere")
    await wait { model.phase == .noSuchPlace("Nowhere") }
    #expect(model.phase == .noSuchPlace("Nowhere"))
  }

  @Test func anApproximateLocationSaysAbout() async throws {
    let model = try await make(services: .sample(.usual, .approximate))
    let following = await open(model)
    defer { following.cancel() }
    #expect(model.access == .approximate)
    #expect(model.items[0].distance == "about 1\u{00A0}km")
  }

  @Test func nothingFoundAndNoConnectionAreDifferent() async throws {
    let empty = try await make(services: .sample(.none))
    let first = await open(empty)
    await wait { empty.phase == .empty }
    #expect(empty.phase == .empty)
    let offline = try await make(services: .sample(.offline))
    let second = await open(offline)
    #expect(offline.phase == .offline)
    first.cancel()
    second.cancel()
  }

  @Test func theSystemErrorBehindAMapErrorCounts() {
    let network = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
    let wrapped = NSError(domain: MKErrorDomain, code: Int(MKError.serverFailure.rawValue), userInfo: [NSUnderlyingErrorKey: network])
    #expect(AppleStationSearch.reason(wrapped) == .offline)
    #expect(AppleStationSearch.reason(NSError(domain: MKErrorDomain, code: Int(MKError.loadingThrottled.rawValue))) == .failed)
  }

  // MARK: The map

  @Test func movingTheMapOnlyOffersASearch() async throws {
    let search = HeldSearch()
    let model = try await make(services: StationServices { search } location: { SampleLocation() })
    let following = Task { await model.followLocation() }
    defer { following.cancel() }
    await wait { search.asked.count == 1 }
    search.answer(0, five)
    await wait { model.phase == .ready }

    let near = search.asked[0]
    model.mapSettled(at: near, byOwner: true)
    #expect(model.searchHere == .hidden)
    var away = near
    away.center.longitude += near.span.longitudeDelta
    model.mapSettled(at: away, byOwner: false)
    #expect(model.searchHere == .hidden, "The app moved the map itself")
    model.mapSettled(at: away, byOwner: true)
    #expect(model.searchHere == .offered)
    #expect(search.asked.count == 1)

    model.searchVisibleArea()
    #expect(model.searchHere == .hidden)
    await wait { search.asked.count == 2 }
    #expect(search.asked[1].center.longitude == away.center.longitude)

    away.span = MKCoordinateSpan(latitudeDelta: 5, longitudeDelta: 5)
    search.answer(1, ["B"])
    await wait { model.phase == .ready }
    model.mapSettled(at: away, byOwner: true)
    #expect(model.searchHere == .tooFar)
  }

  // MARK: Zooming out

  /// One pump around the corner is not an answer: the owner wants to see a few.
  @Test func withFewPumpsNearbyItLooksFurtherBeforeItShowsThem() async throws {
    let search = HeldSearch()
    let model = try await make(services: StationServices { search } location: { SampleLocation() })
    let following = Task { await model.followLocation() }
    defer { following.cancel() }
    await wait { search.asked.count == 1 }
    search.answer(0, ["A"])
    await wait { search.asked.count == 2 }
    #expect(model.phase == .loading)
    #expect(search.asked[1].span.latitudeDelta > search.asked[0].span.latitudeDelta * 2)
    search.answer(1, five, north: 4)
    await wait { model.phase == .ready }
    #expect(model.items.map(\.place.name) == five)
    let height = try #require(model.move?.region.span.latitudeDelta) * 111
    #expect(height > 32, "All five are 16 km away or less, and fit on the map")
  }

  @Test func theFewNearbyStayWhenLookingFurtherFails() async throws {
    let search = HeldSearch()
    let model = try await make(services: StationServices { search } location: { SampleLocation() })
    let following = Task { await model.followLocation() }
    defer { following.cancel() }
    await wait { search.asked.count == 1 }
    search.answer(0, ["A"])
    await wait { search.asked.count == 2 }
    search.fail(1, StationSearchError.failed)
    await wait { model.phase == .ready }
    #expect(model.items.map(\.place.name) == ["A"])
  }

  @Test func zoomingOutAddsPumpsAndKeepsTheOnesThere() async throws {
    let search = HeldSearch()
    let model = try await make(services: StationServices { search } location: { SampleLocation() })
    let following = Task { await model.followLocation() }
    defer { following.cancel() }
    await wait { search.asked.count == 1 }
    search.answer(0, five)
    await wait { model.phase == .ready }
    model.select("B", onMap: true)
    let move = model.move

    var wide = search.asked[0]
    wide.span = MKCoordinateSpan(latitudeDelta: wide.span.latitudeDelta * 2, longitudeDelta: wide.span.longitudeDelta * 2)
    model.mapSettled(at: wide, byOwner: false)
    #expect(model.searchHere == .hidden, "The app moved the map itself")
    model.mapSettled(at: wide, byOwner: true)
    await wait { search.asked.count == 2 }
    #expect(model.searchHere == .searching)
    #expect(model.phase == .ready, "The list stays while it looks")
    search.answer(1, ["B", "F"], north: 9)
    await wait { model.items.count == 6 }
    #expect(Set(model.items.map(\.place.name)) == Set(five + ["F"]))
    #expect(model.searchHere == .hidden)
    #expect(model.selectedID == "B")
    #expect(model.move == move, "The map stays where the owner put it")

    // Closer again: everything there is known.
    model.mapSettled(at: search.asked[0], byOwner: true)
    #expect(model.searchHere == .hidden)
    #expect(search.asked.count == 2)
  }

  @Test func whenZoomingOutFindsNothingNewBecauseOfAnErrorTheListStays() async throws {
    let search = HeldSearch()
    let model = try await make(services: StationServices { search } location: { SampleLocation() })
    let following = Task { await model.followLocation() }
    defer { following.cancel() }
    await wait { search.asked.count == 1 }
    search.answer(0, five)
    await wait { model.phase == .ready }
    var wide = search.asked[0]
    wide.span.latitudeDelta *= 2
    model.mapSettled(at: wide, byOwner: true)
    await wait { search.asked.count == 2 }
    search.fail(1, StationSearchError.offline)
    await wait { model.searchHere == .offered }
    #expect(model.searchHere == .offered)
    #expect(model.phase == .ready)
    #expect(model.items.count == 5)
  }

  @Test func zoomingOutWhileItLoadsCountsToo() async throws {
    let search = HeldSearch()
    let model = try await make(services: StationServices { search } location: { SampleLocation() })
    let following = Task { await model.followLocation() }
    defer { following.cancel() }
    await wait { search.asked.count == 1 }
    let move = model.move
    var wide = search.asked[0]
    wide.span.latitudeDelta *= 2
    model.mapSettled(at: wide, byOwner: true)
    search.answer(0, five)
    await wait { search.asked.count == 2 }
    #expect(search.asked[1].span.latitudeDelta == wide.span.latitudeDelta)
    #expect(model.move == move)
  }

  /// Pins on top of each other cannot be read or tapped. The list still has them all.
  @Test func pinsThatWouldOverlapWaitForACloserLook() async throws {
    let search = HeldSearch()
    let model = try await make(services: StationServices { search } location: { SampleLocation() })
    let following = Task { await model.followLocation() }
    defer { following.cancel() }
    await wait { search.asked.count == 1 }
    search.answer(0, five, north: 0.5)
    await wait { model.phase == .ready }
    let center = home
    model.mapSettled(at: MKCoordinateRegion(center: center, latitudinalMeters: 5_000, longitudinalMeters: 5_000), byOwner: false)
    #expect(model.pins.count == 5)
    model.mapSettled(at: MKCoordinateRegion(center: center, latitudinalMeters: 50_000, longitudinalMeters: 50_000), byOwner: false)
    #expect(model.pins.map(\.place.name) == ["A"])
    #expect(model.items.count == 5)
    model.select("D", onMap: false)
    #expect(model.pins.map(\.place.name).contains("D"), "The chosen one always shows")
  }

  @Test func anOutdatedAnswerIsIgnored() async throws {
    let search = HeldSearch()
    let model = try await make(services: StationServices { search } location: { SampleLocation() })
    let following = Task { await model.followLocation() }
    defer { following.cancel() }
    await wait { search.asked.count == 1 }
    model.mapSettled(at: search.asked[0], byOwner: false)
    model.searchVisibleArea()
    await wait { search.asked.count == 2 }
    search.answer(1, five)
    await wait { model.phase == .ready }
    search.answer(0, ["Old"])
    try await Task.sleep(for: .milliseconds(50))
    #expect(model.items.map(\.place.name) == five)
    #expect(model.phase == .ready)
  }

  @Test func walkingUpdatesTheDistanceWithoutSearchingAgain() async throws {
    let search = HeldSearch()
    let (stream, location) = AsyncStream.makeStream(of: OwnerLocation.self)
    let model = try await make(services: StationServices { search } location: { GivenLocation(stream: stream) })
    let following = Task { await model.followLocation() }
    defer { following.cancel() }
    location.yield(.exact(home))
    await wait { search.asked.count == 1 }
    search.answer(0, five)
    await wait { model.phase == .ready }
    #expect(model.items[0].distance == "0.1\u{00A0}km")
    location.yield(.exact(.init(latitude: home.latitude + 0.018, longitude: home.longitude)))
    await wait { model.items[0].distance == "2.0\u{00A0}km" }
    #expect(model.items[0].distance == "2.0\u{00A0}km")
    #expect(search.asked.count == 1)
  }

  @Test func selectingMovesTheMapOnceAndKeepsItsZoom() async throws {
    let model = try await make()
    let following = await open(model)
    defer { following.cancel() }
    let region = try #require(model.move?.region)
    model.mapSettled(at: region, byOwner: false)
    let hill = try #require(model.items.first { $0.place.name == "Hill Stop" })
    model.select(hill.id, onMap: true)
    #expect(model.selections == 1)
    #expect(model.wasSelectedOnMap)
    #expect(model.move?.region.center.latitude == hill.place.coordinate.latitude)
    #expect(model.move?.region.span.latitudeDelta == region.span.latitudeDelta)
    #expect(model.pick?.station == Station(name: "Hill Stop", placeID: "sample-hill"))
    model.select(hill.id, onMap: false)
    #expect(model.selections == 1, "One haptic for one choice")
    model.select(nil, onMap: true)
    #expect(model.pick == nil)
    #expect(model.selections == 1)
  }

  @Test func theStationOfTheFillStartsSelected() async throws {
    let model = try await make(current: Station(name: "Lake Road Fuels", placeID: "sample-lake"))
    let following = await open(model)
    defer { following.cancel() }
    #expect(model.selected?.name == "Lake Road Fuels")
    #expect(model.selections == 0)
  }
}

@MainActor
struct FillStationTests {
  private let car = Example.car()

  private func fill(_ day: String, km: Decimal, price: Decimal = 104, at place: Station) -> EnergyEntry {
    var entry = Example.fill(car, day, km: km, liters: 30, price: price)
    entry.place = place
    return entry
  }

  private func draft(_ entries: [EnergyEntry], editing entry: EnergyEntry? = nil, at pick: StationPick? = nil, vehicle: Vehicle? = nil) async -> FillDraft {
    let history = VehicleHistory(vehicle: vehicle ?? car, energyEntries: entries)
    return FillDraft(
      await Example.snapshot(history), editing: entry, at: pick, visits: StationVisits([history]), context: Example.context(),
      format: Format(locale: Example.locale))
  }

  private let lake = Station(name: "Lake Road", placeID: "A")

  @Test func aNewFillStartsWithTheLastStationAndItsLink() async throws {
    let draft = await draft([fill("2026-12-01", km: 10_400, at: lake)])
    #expect(draft.station == "Lake Road")
    #expect(draft.place == lake)
    #expect(draft.lastPaidHere == "₹104.00/L on 1 Dec")
    draft.odometer.text = "10850"
    draft.type("32", for: .quantity)
    let entry = try #require(draft.records().first as? EnergyEntry)
    #expect(entry.station == "Lake Road")
    #expect(entry.stationPlaceID == "A")
  }

  @Test func typingAnotherNameRemovesTheLink() async throws {
    let draft = await draft([fill("2026-12-01", km: 10_400, at: lake)])
    draft.station = "Lake Road"
    #expect(draft.place == lake)
    draft.station = "Village pump"
    #expect(draft.place == Station(name: "Village pump"))
    #expect(draft.lastPaidHere == nil)
    draft.odometer.text = "10850"
    draft.type("32", for: .quantity)
    let entry = try #require(draft.records().first as? EnergyEntry)
    #expect(entry.stationPlaceID == nil)
  }

  @Test func aFillNeedsNoStation() async throws {
    let draft = await draft([])
    draft.odometer.text = "10400"
    draft.type("30", for: .quantity)
    draft.type("3000", for: .total)
    #expect(draft.isReady)
    let entry = try #require(draft.records().first as? EnergyEntry)
    #expect(entry.station.isEmpty && entry.stationPlaceID == nil)
  }

  @Test func choosingAPumpKeepsEverythingThatWasTyped() async {
    let draft = await draft([fill("2026-12-01", km: 10_400, price: 104, at: lake), fill("2026-11-01", km: 10_200, price: 99, at: Station(name: "Hill", placeID: "B"))])
    draft.odometer.text = "10850"
    draft.type("32", for: .quantity)
    draft.type("3400", for: .total)
    draft.note = "Windy"
    draft.isFull = false
    let price = draft.price
    draft.choose(StationPick(station: Station(name: "Hill", placeID: "NEW"), kind: .pump, alternateIDs: ["B"]))
    #expect(draft.station == "Hill")
    #expect(draft.lastPaidHere == "₹99.00/L on 1 Nov")
    #expect((draft.odometer.text, draft.quantity, draft.total, draft.price) == ("10850", "32", "3400", price))
    #expect(draft.note == "Windy")
    #expect(!draft.isFull)
  }

  @Test func editingAnOldFillWorksTheSame() async throws {
    let old = fill("2026-12-01", km: 10_400, at: Station(name: "Old name"))
    let draft = await draft([old, fill("2026-12-15", km: 10_900, at: lake)], editing: old)
    #expect(draft.place == Station(name: "Old name"))
    draft.choose(StationPick(station: lake, kind: .pump))
    // The only fill there is later than this one.
    #expect(draft.lastPaidHere == nil)
    let entry = try #require(draft.records().first as? EnergyEntry)
    #expect(entry.id == old.id)
    #expect(entry.place == lake)
    #expect(entry.unitPrice == old.unitPrice)
  }

  @Test func aPumpFromTheMapOpensTheRightFuel() async {
    var hybrid = Example.car(second: .electric)
    hybrid.id = car.id
    var charge = Example.fill(car, "2026-12-10", km: 10_500, liters: 20)
    charge.source = .electric
    charge.quantity = Quantity(20, .kilowattHours)
    charge.place = Station(name: "Mall charger", placeID: "C")
    let petrol = fill("2026-12-01", km: 10_400, at: lake)

    let pumped = await draft([petrol, charge], at: StationPick(station: Station(name: "Hill", placeID: "B"), kind: .pump), vehicle: hybrid)
    #expect(pumped.source == .petrol)
    #expect(pumped.station == "Hill")
    // A chosen pump stays, and a guess follows the fuel.
    pumped.choose(.electric)
    #expect(pumped.station == "Hill")
    let guessed = await draft([petrol, charge], vehicle: hybrid)
    #expect(guessed.station == "Mall charger")
    guessed.choose(.petrol)
    #expect(guessed.place == lake)

    // The menu switched to a vehicle that cannot use a charger.
    let other = await draft([petrol], at: StationPick(station: Station(name: "Mall charger", placeID: "C"), kind: .charger))
    #expect(other.source == .petrol)
    #expect(other.place == lake)
  }
}
