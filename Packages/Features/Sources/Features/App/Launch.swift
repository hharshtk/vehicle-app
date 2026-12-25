import Foundation
import VehicleCore
import VehicleData
#if DEBUG
  import GarageFixtures
#endif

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
    /// `-garage` takes the ID of a `FixtureScenario`, such as `sample`, `gaps` or `empty`, and `-seed` other figures for it.
    /// Those live only in memory. `-garage disk` is kept between launches, and `-reset YES` empties it first. `-pumps` and
    /// `-location` choose what the map finds, see `StationServices`.
    private static func debugLaunch() -> GarageModel? {
      let arguments = UserDefaults.standard
      guard let garage = arguments.string(forKey: "garage") else { return nil }
      if garage != "disk" {
        guard let scenario = FixtureScenario.named(garage) else {
          preconditionFailure("No scenario called \(garage). There are: \(FixtureScenario.all.map(\.id).joined(separator: ", "))")
        }
        let seed = arguments.string(forKey: "seed").flatMap { UInt64($0) } ?? FixtureOptions.defaultSeed
        return .fixture(scenario, seed: seed, name: garage, notifications: SystemReminderQueue(), stations: .fromLaunchArguments)
      }

      let folder = URL.temporaryDirectory.appending(path: "debug-garage")
      let startsOver = arguments.bool(forKey: "reset")
      return GarageModel(preferences: .suite("debug-disk", isEmptied: startsOver), stations: .fromLaunchArguments) {
        if startsOver { try? FileManager.default.removeItem(at: folder) }
        return try SQLiteGarageStore.open(at: folder.appending(path: "garage.sqlite"))
      }
    }
  #endif
}
