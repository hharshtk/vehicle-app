import CoreLocation
import MapKit
import VehicleCore

/// Asks Apple Maps. What leaves the phone is the area to look in, the kind of place and a typed search, nothing else.
@MainActor
final class AppleStationSearch: StationSearch {
  private var cancelRunning: (() -> Void)?
  /// For directions. Gone with the screen.
  private var items: [String: MKMapItem] = [:]

  func stations(_ kind: StationKind, in region: MKCoordinateRegion) async throws -> [StationPlace] {
    let request = MKLocalPointsOfInterestRequest(coordinateRegion: region)
    request.pointOfInterestFilter = MKPointOfInterestFilter(including: [kind == .charger ? .evCharger : .gasStation])
    return try await run(MKLocalSearch(request: request)) { response in
      self.items = [:]
      return response.mapItems.compactMap { item in
        let place = Self.place(item, kind)
        // Some places come back twice.
        return self.items.updateValue(item, forKey: place.id) == nil ? place : nil
      }
    } ?? []
  }

  func region(of query: String, near region: MKCoordinateRegion?) async throws -> MKCoordinateRegion? {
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

  /// One search at a time. The next one, or closing the screen, cancels it at once and does not wait for Apple's answer.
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

  /// - Returns: `nil` when Apple Maps found nothing.
  private func run<Result: Sendable>(
    _ search: MKLocalSearch, _ read: @escaping @MainActor (MKLocalSearch.Response) -> Result?
  ) async throws -> Result? {
    cancelRunning?()
    let run = Run<Result>(search)
    cancelRunning = { run.cancel() }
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
