import Foundation

/// Everything the station screens say, for pumps and for chargers.
extension StationKind {
  private var isCharger: Bool { self == .charger }

  var symbol: String { isCharger ? "ev.charger.fill" : "fuelpump.fill" }
  /// Lighter, to match the other buttons in a bar.
  var barSymbol: String { isCharger ? "ev.charger" : "fuelpump" }
  /// The row in a fill-up.
  var name: String { isCharger ? String(localized: "Charger") : String(localized: "Pump", comment: "The petrol station of a fill-up") }
  var unnamed: String { isCharger ? String(localized: "Charger without a name") : String(localized: "Pump without a name") }
  var nearby: String { isCharger ? String(localized: "Nearby chargers") : String(localized: "Nearby pumps") }
  var choose: String { isCharger ? String(localized: "Choose a charger") : String(localized: "Choose a pump") }
  var use: String { isCharger ? String(localized: "Use this charger") : String(localized: "Use this pump") }
  var goThere: String { isCharger ? String(localized: "Charge here") : String(localized: "Fill up here") }
  var remove: String { isCharger ? String(localized: "Remove charger") : String(localized: "Remove pump") }
  var typeName: String { isCharger ? String(localized: "Name of the charger") : String(localized: "Name of the pump") }

  func count(_ count: Int) -> String {
    if count == 1 { return isCharger ? String(localized: "1 charger") : String(localized: "1 pump") }
    return isCharger ? String(localized: "\(count) chargers", comment: "How many were found") : String(localized: "\(count) pumps", comment: "How many were found")
  }

  var looking: String { isCharger ? String(localized: "Looking for chargers") : String(localized: "Looking for pumps") }
  var noneTitle: String { isCharger ? String(localized: "No chargers here") : String(localized: "No pumps here") }
  var noneText: String {
    isCharger
      ? String(localized: "Apple Maps knows no chargers in this area. Move the map or search for a place.")
      : String(localized: "Apple Maps knows no pumps in this area. Move the map or search for a place.")
  }
  var failedTitle: String { isCharger ? String(localized: "The chargers did not load") : String(localized: "The pumps did not load") }
  static var offlineTitle: String { String(localized: "You are offline") }
  static func noSuchPlace(_ query: String) -> String { String(localized: "No place called “\(query)”", comment: "What the owner searched for") }
  var startText: String {
    isCharger
      ? String(localized: "Search for a place or move the map to find chargers there.")
      : String(localized: "Search for a place or move the map to find pumps there.")
  }
}
