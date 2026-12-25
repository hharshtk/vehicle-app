#if DEBUG
import Foundation
import GarageFixtures
import Observation
import OSLog
import SwiftUI
import VehicleCore
import VehicleData

/// A second garage for made-up entries, next to the owner's and never mixed with it.
///
/// It has its own database file, preferences and silent reminders. Nothing in here knows the owner's store, so no
/// button of Developer Tools can reach it. That matters because the owner's iPhone runs debug builds with real entries.
@MainActor @Observable
final class TestGarage {
  enum Work { case generating, replacing, resetting }

  /// Where the test garage keeps its things.
  struct Place {
    let folder: URL
    let suite: String

    static var own: Place { Place(folder: .applicationSupportDirectory.appending(path: "TestGarage"), suite: "test-garage") }
    /// Started with `-garage`, the app forgets everything at the next launch, and so does this.
    static var temporary: Place { Place(folder: .temporaryDirectory.appending(path: "test-garage-\(UUID())"), suite: "test-garage-temporary") }
  }

  /// The app on the made-up garage.
  let model: GarageModel
  /// Goes up when it was filled again. The screens then start over with the new entries, which also closes every sheet.
  private(set) var round = 0
  private(set) var isOpen: Bool { didSet { defaults.set(isOpen, forKey: "isOpen") } }
  private(set) var work: Work?
  /// The last action did not work out. The test garage may be half done, and the owner's is as it was.
  var hasFailed = false

  var scenario: FixtureScenario { didSet { defaults.set(scenario.id, forKey: "scenario") } }
  var seed: UInt64 { didSet { defaults.set(String(seed), forKey: "seed") } }

  /// Where the floating button was left: 0 or 1 across, and any share of the height.
  var buttonPlace: UnitPoint {
    didSet {
      defaults.set(buttonPlace.x, forKey: "buttonX")
      defaults.set(buttonPlace.y, forKey: "buttonY")
    }
  }

  @ObservationIgnored private let folder: URL
  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let log = Logger(subsystem: "garage", category: "test garage")

  init(_ place: Place, context: AppContext = AppContext(), stations: StationServices = .apple) {
    guard let choices = UserDefaults(suiteName: place.suite), let preferences = UserDefaults(suiteName: "\(place.suite)-preferences") else {
      preconditionFailure("No preferences called \(place.suite)")
    }
    defaults = choices
    let folder = place.folder
    self.folder = folder
    model = GarageModel(context: context, preferences: Preferences(preferences), notifications: MutedReminderQueue(), stations: stations) {
      try SQLiteGarageStore.open(at: folder.appending(path: "garage.sqlite"))
    }
    isOpen = choices.bool(forKey: "isOpen")
    scenario = choices.string(forKey: "scenario").flatMap(FixtureScenario.named) ?? .sample
    seed = choices.string(forKey: "seed").flatMap { UInt64($0) } ?? FixtureOptions.defaultSeed
    buttonPlace = UnitPoint(x: choices.double(forKey: "buttonX"), y: choices.object(forKey: "buttonY") as? Double ?? 1)
  }

  /// The one for this launch.
  static let current = launch()

  private static func launch() -> TestGarage {
    guard UserDefaults.standard.string(forKey: "garage") != nil else { return TestGarage(.own) }
    let place = Place.temporary
    for suite in [place.suite, "\(place.suite)-preferences"] { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
    return TestGarage(place, stations: .fromLaunchArguments)
  }

  func open() { isOpen = true }
  func close() { isOpen = false }

  /// Adds the scenario to what is there. The same scenario and seed again replaces only itself.
  func generate() async { await run(.generating) { await self.add() } }

  /// Empties the test garage and fills it with the scenario.
  func replace() async {
    await run(.replacing) {
      guard await self.empty() else { return false }
      return await self.add()
    }
  }

  /// Empties the test garage and goes back to the owner's.
  func reset() async {
    await run(.resetting) {
      guard await self.empty() else { return false }
      (self.scenario, self.seed) = (.sample, FixtureOptions.defaultSeed)
      self.close()
      return true
    }
  }

  /// A file that does not open, such as one from a branch with other migrations, is thrown away.
  private func empty() async -> Bool {
    if model.phase == .failed {
      try? FileManager.default.removeItem(at: folder)
      await model.start()
    }
    return await model.deleteEverything()
  }

  private func add() async -> Bool {
    let fixture = await Self.make(scenario, FixtureOptions(model.context, seed: seed))
    guard await model.save(fixture.records) else { return false }
    // Shows what was just made, and not the vehicle that happened to be on stage.
    if let first = fixture.histories.first { model.preferences.vehicleOnStage = first.vehicle.id }
    round += 1
    open()
    return true
  }

  @concurrent
  private static func make(_ scenario: FixtureScenario, _ options: FixtureOptions) async -> Fixture { scenario.make(options) }

  private func run(_ work: Work, _ action: () async -> Bool) async {
    guard self.work == nil else { return }
    self.work = work
    defer { self.work = nil }
    await model.start()
    let isDone = await action()
    model.saveFailed = false  // Said here instead.
    if !isDone { log.error("Could not change the test garage") }
    hasFailed = !isDone
  }
}
#endif
