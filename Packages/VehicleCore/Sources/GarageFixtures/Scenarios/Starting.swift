#if DEBUG
import VehicleCore

/// People who have only just begun.
extension FixtureScenario {
  public static let empty = FixtureScenario(id: "empty", title: "First launch", summary: "Nothing at all. The app asks for a first vehicle.") { _ in }

  public static let new = FixtureScenario(id: "new", title: "First vehicle", summary: "Added today, with no entries yet.") { garage in
    garage.vehicle("Ruby", .hatchback, paint: "#C8102E", .petrol, odometer: 41_236, since: 0, tank: 37)
  }

  public static let one = FixtureScenario(id: "one", title: "First fill-up", summary: "One full tank. The mileage needs one more.") { garage in
    let ruby = garage.vehicle("Ruby", .hatchback, paint: "#C8102E", .petrol, odometer: 41_236, since: -4, tank: 37)
    garage.drive(ruby, Driving(every: 13, distance: 390...520, economy: 16.4...19.2, price: 104.2))
  }
}
#endif
