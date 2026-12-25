import Foundation
import VehicleCore
import VehicleData

extension GarageModel {
  /// The model the app starts with, on the owner's own database. Call it while the app starts, so a tapped
  /// notification finds someone to answer it.
  public static func launch() -> GarageModel {
    #if DEBUG
      if let model = debugLaunch() { return model }
    #endif
    let model = GarageModel {
      try SQLiteGarageStore.open(at: .applicationSupportDirectory.appending(path: "Garage/garage.sqlite"))
    }
    model.listenToNotifications()
    return model
  }

  private func listenToNotifications() {
    let responder = NotificationResponder { [weak self] payload, button in await self?.answer(payload, button) }
    responder.register()
    notificationResponder = responder
  }

  #if DEBUG
    /// Tests and screenshots start from a known garage, never from the owner's.
    ///
    /// `-garage sample`, `large`, `gaps` (what cannot be measured), `one` (one fill-up), `new` (only a vehicle) and `empty` live only in memory. `-garage disk` is kept between launches, and
    /// `-reset YES` empties it first. `-pumps` and `-location` choose what the map finds, see `StationServices`.
    private static func debugLaunch() -> GarageModel? {
      let arguments = UserDefaults.standard
      guard let garage = arguments.string(forKey: "garage"), let defaults = UserDefaults(suiteName: "debug-\(garage)") else { return nil }
      let folder = URL.temporaryDirectory.appending(path: "debug-garage")
      let startsOver = garage != "disk" || arguments.bool(forKey: "reset")
      if startsOver { defaults.removePersistentDomain(forName: "debug-\(garage)") }

      let context = AppContext()
      return GarageModel(context: context, preferences: Preferences(defaults), stations: .fromLaunchArguments) {
        if garage == "disk" {
          if startsOver { try? FileManager.default.removeItem(at: folder) }
          return try SQLiteGarageStore.open(at: folder.appending(path: "garage.sqlite"))
        }
        let store = try SQLiteGarageStore.inMemory()
        switch garage {
        case "sample": try await store.save(SampleGarage.usual(now: context.moment, region: context.region))
        case "new", "one": try await store.save(SampleGarage.starting(now: context.moment, region: context.region, fills: garage == "one" ? 1 : 0))
        case "gaps": try await store.save(SampleGarage.gaps(now: context.moment, region: context.region))
        case "large": try await store.save(SampleGarage.large(now: context.moment, region: context.region))
        default: break
        }
        return store
      }
    }
  #endif
}
