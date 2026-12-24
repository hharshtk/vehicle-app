import Foundation
import Testing
import VehicleCore
@testable import Features

@Suite struct SampleGarageTests {
  /// The app refuses readings that contradict each other, so the sample must not have any.
  @Test(arguments: ["en_IN", "en_US"])
  func itsReadingsRiseWithTheirDates(_ region: String) async throws {
    let records = SampleGarage.usual(now: Example.moment("2026-12-24"), region: RegionDefaults(locale: Locale(identifier: region)))
    let histories = try await Example.store(records).contents().histories
    let conflicts = histories.map { VehicleAnalysis($0).timeline.conflicts.count }
    #expect(conflicts == [0, 0, 0])
  }
}
