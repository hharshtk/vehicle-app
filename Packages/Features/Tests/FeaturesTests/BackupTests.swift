import Foundation
import Testing
import VehicleCore
import VehicleData
@testable import Features

/// They share one temporary folder, so one at a time.
@MainActor @Suite(.serialized)
struct BackupTests {
  private let car = Example.car()

  private func fills() -> [EnergyEntry] {
    [Example.fill(car, "2026-12-01", km: 10_400, liters: 30), Example.fill(car, "2026-12-15", km: 10_850, liters: 30)]
  }

  @Test func aNewPhoneGetsTheGarageBack() async throws {
    let old = try await Example.model([car] + fills())
    let url = try #require(await old.makeBackup())
    #expect(url.lastPathComponent.hasSuffix("backup 2026-12-24.json"))

    let new = try await Example.model([])
    #expect(new.vehicles.isEmpty)
    let backup = try await GarageBackup.read(url)
    #expect(backup.exportedAt == Example.date("2026-12-24"))
    var closed = 0
    let isDone = await new.restore(backup) { closed += 1 }
    #expect(isDone)
    #expect(closed == 1)
    #expect(new.current?.vehicle.name == "Ruby")
    #expect(new.current?.analysis.mileage.latest?.economy?.value(in: .kmPerLiter) == 15)
    #expect(new.notice?.text == "Backup restored")
  }

  @Test func theTemporaryFileIsRemoved() async throws {
    let model = try await Example.model([car])
    let url = try #require(await model.makeBackup())
    #expect(FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
    model.removeBackupFile()
    #expect(!FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
  }

  @Test func aBrokenBackupChangesNothingAndKeepsTheSheetOpen() async throws {
    let old = try await Example.model([car] + fills())
    var backup = try await GarageBackup.read(try #require(await old.makeBackup()))
    backup.records.removeAll { $0 is Vehicle }
    let other = Example.car()
    let new = try await Example.model([other])
    let isDone = await new.restore(backup) { Issue.record("The sheet closed") }
    #expect(!isDone)
    #expect(new.vehicles.map(\.id) == [other.id])
    #expect(new.notice == nil)
  }

  @Test func theLastBackupIsRememberedUntilEverythingIsDeleted() async throws {
    let defaults = UserDefaults(suiteName: "tests-\(UUID())")!
    Preferences(defaults).lastBackup = Example.date("2026-12-24")
    let preferences = Preferences(defaults)
    #expect(preferences.lastBackup == Example.date("2026-12-24"))
    preferences.reset()
    #expect(Preferences(defaults).lastBackup == nil)
  }
}
