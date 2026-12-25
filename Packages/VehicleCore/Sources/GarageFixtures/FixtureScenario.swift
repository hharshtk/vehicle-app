#if DEBUG
import VehicleCore

/// One situation worth testing, by name.
///
/// To add one, write a `static let` in `Scenarios` and list it in `all`. Developer Tools, `-garage <id>`, previews and
/// the tests that check every scenario then have it too.
public struct FixtureScenario: Identifiable, Sendable {
  /// Also the launch argument: `-garage overdue`.
  public let id: String
  public let title: String
  public let summary: String
  /// Mistakes that are the point of the scenario. Any other one fails the tests, and so does one that is missing.
  public let expectedProblems: Set<FixtureProblem.Kind>
  private let build: @Sendable (inout FixtureBuilder) -> Void

  public init(
    id: String, title: String, summary: String, expectedProblems: Set<FixtureProblem.Kind> = [],
    build: @escaping @Sendable (inout FixtureBuilder) -> Void
  ) {
    self.id = id
    self.title = title
    self.summary = summary
    self.expectedProblems = expectedProblems
    self.build = build
  }

  public func make(_ options: FixtureOptions) -> Fixture {
    var builder = FixtureBuilder(scenario: id, options: options)
    build(&builder)
    return Fixture(options: options, records: builder.records)
  }

  /// In the order Developer Tools lists them.
  public static let all: [FixtureScenario] = [
    .empty, .new, .one, .regular, .sample, .fleet, .history, .partial, .gaps, .maintenance, .insurance, .loans, .upcoming, .overdue, .large,
  ]

  public static func named(_ id: String) -> FixtureScenario? { all.first { $0.id == id } }
}
#endif
