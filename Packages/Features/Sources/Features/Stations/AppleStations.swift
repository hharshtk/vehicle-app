import CoreLocation
import MapKit
import VehicleCore

/// Asks Apple Maps. What leaves the phone is the area to look in, the kind of place and a typed search, nothing else.
@MainActor
final class AppleStationSearch: StationSearch {
  private var cancels: [() -> Void] = []
  /// For directions. Gone with the screen.
  private var items: [String: MKMapItem] = [:]

  /// Two requests, because neither is enough alone. The one for points of interest finds everything, but only about a
  /// kilometre around the middle, however large the region is. The one in words covers the region, but gives 25 at most.
  func stations(_ kind: StationKind, in region: MKCoordinateRegion) async throws -> [StationPlace] {
    cancelRunning()
    async let middle = inTheMiddle(kind, region)
    let words = await inWords(kind, region)
    var answers = [await middle, words]
    if case .success(let places) = words, places.count >= Self.mostInOneAnswer {
      // There are more than it told, so ask for each quarter.
      let quarters = Self.quarters(of: region)
      async let a = inWords(kind, quarters[0])
      async let b = inWords(kind, quarters[1])
      async let c = inWords(kind, quarters[2])
      async let d = inWords(kind, quarters[3])
      answers += [await a, await b, await c, await d]
    }
    try Task.checkCancellation()
    let found = answers.compactMap { try? $0.get() }
    // One answer is enough. Only without any is it an error.
    if found.isEmpty, let first = answers.first { return try first.get() }
    var known: Set<String> = []
    return found.joined().filter { known.insert($0.id).inserted }
  }

  /// Apple Maps gives 25 places at most. Some are dropped below, so this is a little less.
  private static let mostInOneAnswer = 20

  private func inTheMiddle(_ kind: StationKind, _ region: MKCoordinateRegion) async -> Result<[StationPlace], any Error> {
    let request = MKLocalPointsOfInterestRequest(coordinateRegion: region)
    request.pointOfInterestFilter = MKPointOfInterestFilter(including: [kind.category])
    return await answer(MKLocalSearch(request: request), kind)
  }

  private func inWords(_ kind: StationKind, _ region: MKCoordinateRegion) async -> Result<[StationPlace], any Error> {
    // Not text for the owner: Apple Maps understands it in every country, and the filter does the rest.
    let request = MKLocalSearch.Request(naturalLanguageQuery: kind == .charger ? "EV charger" : "fuel", region: region)
    request.pointOfInterestFilter = MKPointOfInterestFilter(including: [kind.category])
    request.resultTypes = .pointOfInterest
    request.regionPriority = .required
    return await answer(MKLocalSearch(request: request), kind)
  }

  static func quarters(of region: MKCoordinateRegion) -> [MKCoordinateRegion] {
    let half = MKCoordinateSpan(latitudeDelta: region.span.latitudeDelta / 2, longitudeDelta: region.span.longitudeDelta / 2)
    return [(-0.5, -0.5), (-0.5, 0.5), (0.5, -0.5), (0.5, 0.5)].map { north, east in
      let center = CLLocationCoordinate2D(
        latitude: region.center.latitude + north * half.latitudeDelta, longitude: region.center.longitude + east * half.longitudeDelta)
      return MKCoordinateRegion(center: center, span: half)
    }
  }

  private func answer(_ search: MKLocalSearch, _ kind: StationKind) async -> Result<[StationPlace], any Error> {
    do {
      return .success(
        try await run(search) { response in
          response.mapItems.compactMap { item in
            // The search in words lets some others through, such as a shop next to a pump.
            guard item.pointOfInterestCategory == kind.category else { return nil }
            let place = Self.place(item, kind)
            self.items[place.id] = item
            return place
          }
        } ?? [])
    } catch { return .failure(error) }
  }

  func region(of query: String, near region: MKCoordinateRegion?) async throws -> MKCoordinateRegion? {
    cancelRunning()
    let request = MKLocalSearch.Request(naturalLanguageQuery: query)
    if let region { request.region = region }
    return try await run(MKLocalSearch(request: request)) { response in
      // With several matches the whole region spans all of them, so go to the best one.
      response.mapItems.count == 1
        ? response.boundingRegion
        : response.mapItems.first.map { MKCoordinateRegion(center: $0.location.coordinate, latitudinalMeters: 0, longitudinalMeters: 0) }
    }
  }

  func openDirections(to place: StationPlace) {
    let item = items[place.id] ?? {
      let item = MKMapItem(location: CLLocation(latitude: place.coordinate.latitude, longitude: place.coordinate.longitude), address: nil)
      item.name = place.name
      return item
    }()
    item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
  }

  private static func place(_ item: MKMapItem, _ kind: StationKind) -> StationPlace {
    StationPlace(
      name: item.name ?? kind.unnamed, address: item.address.map { $0.shortAddress ?? $0.fullAddress } ?? "", coordinate: item.location.coordinate,
      placeID: item.identifier?.rawValue, alternateIDs: Set(item.alternateIdentifiers.map(\.rawValue)))
  }

  /// The next search, or closing the screen, cancels it at once and does not wait for Apple's answer.
  @MainActor
  private final class Run<Result: Sendable> {
    private let search: MKLocalSearch
    private var waiting: CheckedContinuation<Result?, any Error>?

    init(_ search: MKLocalSearch) { self.search = search }

    func start(_ read: @escaping @MainActor (MKLocalSearch.Response) -> Result?) async throws -> Result? {
      try Task.checkCancellation()
      return try await withCheckedThrowingContinuation { continuation in
        waiting = continuation
        search.start { response, error in
          if let response { return self.finish(.success(read(response))) }
          let nothing = (error as? MKError)?.code == .placemarkNotFound
          self.finish(nothing ? .success(nil) : .failure(error.map(AppleStationSearch.reason) ?? .failed))
        }
      }
    }

    func cancel() {
      search.cancel()
      finish(.failure(CancellationError()))
    }

    private func finish(_ result: Swift.Result<Result?, any Error>) {
      waiting?.resume(with: result)
      waiting = nil
    }
  }

  private func cancelRunning() {
    cancels.forEach { $0() }
    cancels = []
  }

  /// - Returns: `nil` when Apple Maps found nothing.
  private func run<Result: Sendable>(
    _ search: MKLocalSearch, _ read: @escaping @MainActor (MKLocalSearch.Response) -> Result?
  ) async throws -> Result? {
    let run = Run<Result>(search)
    cancels.append { run.cancel() }
    return try await withTaskCancellationHandler {
      try await run.start(read)
    } onCancel: {
      Task { @MainActor in run.cancel() }
    }
  }

  /// Apple Maps wraps the network's own error, so this looks at every layer.
  nonisolated static func reason(_ error: any Error) -> StationSearchError {
    var next: NSError? = error as NSError
    while let error = next {
      let offline = [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed, NSURLErrorInternationalRoamingOff]
      if error.domain == NSURLErrorDomain, offline.contains(error.code) { return .offline }
      next = error.userInfo[NSUnderlyingErrorKey] as? NSError
    }
    return .failed
  }
}

extension StationKind {
  fileprivate var category: MKPointOfInterestCategory { self == .charger ? .evCharger : .gasStation }
}

/// Asks for "while using" on the first use, and lets go of the location as soon as nobody listens.
struct PhoneLocation: LocationSource {
  func updates() -> AsyncStream<OwnerLocation> {
    AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
      let task = Task {
        let session = CLServiceSession(authorization: .whenInUse)
        defer {
          session.invalidate()
          continuation.finish()
        }
        do {
          for try await update in CLLocationUpdate.liveUpdates() {
            if update.authorizationDenied || update.authorizationDeniedGlobally || update.authorizationRestricted {
              continuation.yield(.refused)
            } else if let coordinate = update.location?.coordinate {
              continuation.yield(update.accuracyLimited ? .approximate(coordinate) : .exact(coordinate))
            } else if update.locationUnavailable {
              continuation.yield(.unavailable)
            }
          }
        } catch {
          continuation.yield(.unavailable)
        }
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }
}
