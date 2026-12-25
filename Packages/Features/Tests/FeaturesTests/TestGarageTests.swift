import Foundation
import GarageFixtures
import Testing
import VehicleCore
import VehicleData
@testable import Features

/// Developer Tools may do anything to the test garage and nothing to the owner's.
@MainActor @Suite struct TestGarageTests {
  private let place = TestGarage.Place(folder: .temporaryDirectory.appending(path: "tests-\(UUID())"), suite: "tests-\(UUID())")

  private func make() -> TestGarage { TestGarage(place, context: Example.context(), stations: .sample()) }

  @Test func theOwnersGarageStaysAsItWas() async throws {
    let car = Example.car()
    let own = try await Example.model([car, Example.fill(car, "2026-12-01", km: 10_400, liters: 30)])
    own.preferences.vehicleOnStage = car.id
    let before = own.contents.histories

    let garage = make()
    garage.scenario = .overdue
    await garage.generate()
    #expect(garage.isOpen)
    #expect(garage.model.vehicles.map(\.vehicle.name) == ["Late"])
    await garage.replace()
    await garage.reset()

    await own.refresh()
    #expect(own.contents.histories == before)
    #expect(own.preferences.vehicleOnStage == car.id)
  }

  /// Neither the file nor the preferences are ones the app itself uses.
  @Test func itHasItsOwnPlace() {
    #expect(TestGarage.Place.own.folder.lastPathComponent == "TestGarage")
    #expect(TestGarage.Place.own.folder != URL.applicationSupportDirectory.appending(path: "Garage"))
    #expect(TestGarage.Place.own.suite != Bundle.main.bundleIdentifier)
  }

  @Test func generateAddsAndReplaceStartsOver() async {
    let garage = make()
    garage.scenario = .regular
    await garage.generate()
    // Again with the same seed is the same car.
    await garage.generate()
    #expect(garage.model.vehicles.count == 1)
    garage.seed = 12
    await garage.generate()
    #expect(garage.model.vehicles.count == 2)
    garage.scenario = .sample
    await garage.generate()
    #expect(garage.model.vehicles.count == 5)
    #expect(garage.model.current?.vehicle.name == "Ruby")

    garage.scenario = .maintenance
    await garage.replace()
    #expect(garage.model.vehicles.map(\.vehicle.name) == ["Workshop", "Torque"])
    #expect(!garage.hasFailed)
    #expect(garage.work == nil)
  }

  @Test func itIsRememberedUntilItIsReset() async {
    let first = make()
    (first.scenario, first.seed) = (.fleet, 77)
    await first.generate()

    let second = make()
    #expect(second.isOpen)
    #expect(second.scenario.id == "fleet")
    #expect(second.seed == 77)
    await second.model.start()
    #expect(second.model.vehicles.count == 7)
    #expect(second.model.garage.archived.count == 1)

    await second.reset()
    #expect(!second.isOpen)
    #expect(second.model.vehicles.isEmpty)
    #expect(second.seed == FixtureOptions.defaultSeed)
  }

  @Test func aFileThatDoesNotOpenCanBeReset() async throws {
    try FileManager.default.createDirectory(at: place.folder, withIntermediateDirectories: true)
    try Data("not a database, but long enough to look at".utf8).write(to: place.folder.appending(path: "garage.sqlite"))
    let garage = make()
    await garage.generate()
    #expect(garage.hasFailed)
    #expect(!garage.isOpen)
    await garage.replace()
    #expect(!garage.hasFailed)
    #expect(garage.model.vehicles.count == 3)
  }

  @Test func remindersCanBeTriedWithoutSendingAny() async {
    let garage = make()
    garage.scenario = .upcoming
    await garage.generate()
    #expect(await garage.model.turnOnReminders())
    #expect(garage.model.reminders.permission == .allowed)
  }

  /// What previews, tests and `-garage` start from.
  @Test(arguments: FixtureScenario.all.map(\.id))
  func everyScenarioOpensInTheApp(_ id: String) async throws {
    let scenario = try #require(FixtureScenario.named(id))
    let model = GarageModel.fixture(scenario, context: Example.context(), name: "tests-\(id)")
    await model.start()
    #expect(model.phase == .ready)
    let fixture = scenario.make(FixtureOptions(Example.context()))
    #expect(model.vehicles.count + model.garage.archived.count == fixture.all(Vehicle.self).count)
    #expect(model.garage.due.map(\.id) == fixture.due.map(\.id))
  }
}
