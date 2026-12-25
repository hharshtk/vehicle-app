#if DEBUG
import Foundation
import GarageFixtures
import SwiftUI
import VehicleCore
import VehicleData

extension FixtureOptions {
  /// Today, in the units of this phone.
  init(_ context: AppContext, seed: UInt64 = defaultSeed) { self.init(now: context.moment, region: context.region, seed: seed) }
}

extension GarageModel {
  /// The app's own model on a made-up garage that lives only in memory. For previews, tests and launch arguments.
  ///
  /// - Parameter name: Preferences are kept apart under this name, and emptied first.
  static func fixture(
    _ scenario: FixtureScenario, seed: UInt64 = FixtureOptions.defaultSeed, context: AppContext = AppContext(), name: String = "fixture",
    notifications: any ReminderQueue = MutedReminderQueue(), stations: StationServices = .sample()
  ) -> GarageModel {
    GarageModel(context: context, preferences: .suite("debug-\(name)", isEmptied: true), notifications: notifications, stations: stations) {
      let store = try SQLiteGarageStore.inMemory()
      try await store.save(scenario.make(FixtureOptions(context, seed: seed)).records)
      return store
    }
  }
}

extension Preferences {
  /// Never the owner's own, which are in `UserDefaults.standard`.
  static func suite(_ name: String, isEmptied: Bool = false) -> Preferences {
    guard let defaults = UserDefaults(suiteName: name) else { preconditionFailure("No preferences called \(name)") }
    if isEmptied { defaults.removePersistentDomain(forName: name) }
    return Preferences(defaults)
  }
}

/// Lets reminders be switched on without asking iOS or sending any. The real queue holds the owner's reminders, and
/// filling it from a made-up garage would replace them.
actor MutedReminderQueue: ReminderQueue {
  private var isAllowed = false

  func permission() -> ReminderPermission { isAllowed ? .allowed : .notAsked }

  func askPermission() -> Bool {
    isAllowed = true
    return true
  }

  func replace(with requests: [ReminderRequest], openTopics: Set<String>) {}
  func postpone(_ request: ReminderRequest, to day: CalendarDate) {}
}

/// Any screen in a preview, on any scenario: `GaragePreview(.overdue) { DueView() }`.
struct GaragePreview<Content: View>: View {
  @State private var model: GarageModel
  @State private var router = Router()
  private let content: Content

  init(_ scenario: FixtureScenario = .sample, seed: UInt64 = FixtureOptions.defaultSeed, context: AppContext = AppContext(), @ViewBuilder content: () -> Content) {
    _model = State(initialValue: .fixture(scenario, seed: seed, context: context, name: "preview-\(scenario.id)"))
    self.content = content()
  }

  var body: some View {
    ZStack { if model.phase == .ready { content } }
      .environment(model)
      .environment(router)
      .task { await model.start() }
  }
}
#endif
