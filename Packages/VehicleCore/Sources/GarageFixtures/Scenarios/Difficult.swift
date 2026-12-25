#if DEBUG
import Foundation
import VehicleCore

/// Logs that are hard to calculate with, and one that is hard to keep fast.
extension FixtureScenario {
  public static let partial = FixtureScenario(
    id: "partial", title: "Partial fills", summary: "A scooter filled for round amounts, and an electric car that is rarely charged full."
  ) { garage in
    let scooter = garage.vehicle("Splash", .scooter, paint: "#12857A", .petrol, odometer: 6_400, since: -180, tank: 6)
    garage.drive(scooter, Driving(every: 5, distance: 60...95, economy: 42...50, price: 104) { ($0.fullEvery, $0.partialAmount) = (4, 50) })
    let car = garage.vehicle("Nibble", .hatchback, paint: "#F4F4F2", .electric, odometer: 11_000, since: -150, tank: 75)
    garage.drive(car, Driving(every: 4, distance: 80...130, economy: 5.8...6.8, price: 9.5) { $0.fullEvery = 5 })
  }

  public static let gaps = FixtureScenario(
    id: "gaps", title: "Missing data", summary: "A mistyped reading, missed fills, two fuels, an empty log and one with the bare minimum.",
    expectedProblems: [.odometerConflict]
  ) { garage in
    let typo = garage.vehicle("Typo", .sedan, paint: "#1F3F8F", .petrol, odometer: 20_000, since: -90, tank: 40)
    for (days, odometer, liters, isFull, isMissed) in [
      (-88, 20_050, 32, true, false), (-76, 20_260, 12, false, false), (-70, 20_500, 18, true, false), (-58, 20_950, 24, true, false),
      (-46, 29_410, 30, true, false), (-34, 21_860, 30, true, false), (-22, 22_310, 30, true, false), (-8, 23_200, 31, true, true),
    ] as [(Int, Decimal, Decimal, Bool, Bool)] {
      garage.fill(typo, days, odometer: odometer, Quantity(liters, .liters), isFull: isFull, isMissed: isMissed)
    }
    garage.expense(typo, -40, .insurance, "Yearly insurance with roadside help and zero depreciation cover", "Safe Drive", 11_400)

    let both = garage.vehicle("Both", .hatchback, paint: "#12857A", .petrol, odometer: 5_000, since: -89, tank: 35) { $0.secondaryEnergy = .cng }
    garage.fill(both, -40, odometer: 5_100, Quantity(20, .liters))
    garage.fill(both, -30, odometer: 5_300, Quantity(8, .kilograms), source: .cng)
    garage.fill(both, -12, odometer: 5_640, Quantity(22, .liters))
    garage.vehicle("New", .scooter, paint: "#C8102E", .petrol, odometer: 10, since: -88, tank: 5)

    // No tank size, pumps, titles, dates or numbers: everything the forms do not insist on.
    let bare = garage.vehicle("Bare", .van, paint: "#6B7280", .diesel, odometer: 70_000, since: -87)
    garage.drive(bare, Driving(every: 9, distance: 250...400, economy: 11...13, price: 90) { ($0.missedEvery, $0.stations) = (3, []) })
    garage.expense(bare, -50, .repair, "", "", 2_300)
    garage.document(bare, .insurance, until: nil)
    garage.document(bare, .other, until: nil)
  }

  /// The size the quality bar is measured with.
  public static let large = FixtureScenario(id: "large", title: "Speed test", summary: "10 vehicles with about 500 entries each.") { garage in
    for index in 0..<10 {
      let car = garage.vehicle(
        "Vehicle \(index + 1)", BodyType.allCases[index % BodyType.allCases.count], paint: ["#C8102E", "#1F3F8F", "#12857A", "#6B7280"][index % 4],
        .petrol, odometer: 1_000, since: -2_000, tank: 40)
      garage.plan(car, .oil, every: 10_000, startedOn: -2_000, at: 1_000)
      garage.drive(car, Driving(every: 5, distance: 100...180, economy: 14...19, price: 100) { $0.partialEvery = 6 })
      for day in stride(from: -1_990, to: 0, by: 20) { garage.expense(car, day, .parking, "", "Car park \(day)", 80) }
    }
  }
}
#endif
