import XCTest

extension XCUIApplication {
  /// Opens the app on a made-up garage that is forgotten afterwards, in English and with Indian units.
  ///
  /// - Parameters:
  ///   - scenario: The ID of a `FixtureScenario`. The app stops with a list of them when there is none by that name.
  ///   - more: Other launch arguments, such as `["-tab", "due"]`.
  func launch(garage scenario: String, seed: UInt64? = nil, _ more: [String] = []) {
    launchArguments = ["-garage", scenario, "-AppleLanguages", "(en)", "-AppleLocale", "en_IN"] + more
    if let seed { launchArguments += ["-seed", "\(seed)"] }
    launch()
  }
}
