import DesignSystem
import Foundation
import VehicleCore

/// Turns a finding into its sentence.
@MainActor
struct FindingText {
  let vehicle: Vehicle
  let model: GarageModel

  func text(_ finding: Finding?) -> String? {
    guard let finding else { return nil }
    let format = model.format
    func percent(_ change: Decimal) -> String { format.percent(abs(change)) }
    let isElectric = vehicle.primaryEnergy == .electric
    switch finding {
    case .lastTank(let change):
      return switch (isElectric, change > 0) {
      case (false, true): String(localized: "Your last tank went \(percent(change)) further than usual.")
      case (false, false): String(localized: "Your last tank went \(percent(change)) less far than usual.")
      case (true, true): String(localized: "Your last charge went \(percent(change)) further than usual.")
      case (true, false): String(localized: "Your last charge went \(percent(change)) less far than usual.")
      }
    case .lastTankUsual:
      return isElectric ? String(localized: "Your last charge went as far as usual.") : String(localized: "Your last tank went as far as usual.")
    case .topSpend(let kind, let share):
      let name = String(localized: model.style(kind).name)
      return share >= 1
        ? String(localized: "Everything went to \(name.localizedLowercase).", comment: "The value is a category such as fuel")
        : String(localized: "\(name) is \(percent(share)) of what you spend.", comment: "The first value is a category such as Fuel")
    case .energyShare(let share):
      return isElectric
        ? String(localized: "Charging is \(percent(share)) of what driving costs you.") : String(localized: "Fuel is \(percent(share)) of what driving costs you.")
    case .price(let change):
      return change > 0
        ? String(localized: "You pay \(percent(change)) more than at the start of this period.")
        : String(localized: "You pay \(percent(change)) less than at the start of this period.")
    case .priceSteady: return String(localized: "The price you pay has barely moved.")
    case .distance(let month, let change):
      let name = format.monthName(month)
      return change >= 0
        ? String(localized: "You drove \(percent(change)) more in \(name) than the month before.")
        : String(localized: "You drove \(percent(change)) less in \(name) than the month before.")
    }
  }
}
