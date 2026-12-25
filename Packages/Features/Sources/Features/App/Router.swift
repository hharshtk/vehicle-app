import Observation
import SwiftUI
import VehicleCore

enum AppTab: Hashable { case garage, log, stats, due, add }

enum AddKind: String, CaseIterable, Identifiable {
  case fuel, service, expense, payment, loan, odometer
  var id: Self { self }
}

/// Which tab and sheet are open.
@MainActor @Observable
final class Router {
  enum Sheet: Identifiable {
    case add(AddKind, at: StationPick? = nil)
    case stations
    case edit(LogItem)
    case upkeep(UpkeepForm)
    case detail(LogItem)
    case newVehicle
    case vehicle(UUID)
    case loan(UUID)
    case plate(UUID)
    case settings

    var id: String {
      switch self {
      case .add: "add"
      case .stations: "stations"
      case .edit(let item): "edit-\(item.id)"
      case .upkeep(let form): form.id
      case .detail(let item): "detail-\(item.id)"
      case .newVehicle: "newVehicle"
      case .vehicle(let id): "vehicle-\(id)"
      case .loan(let id): "loan-\(id)"
      case .plate(let id): "plate-\(id)"
      case .settings: "settings"
      }
    }
  }

  var tab = AppTab.garage
  var sheet: Sheet?

  /// The Add button looks like a tab but opens a sheet over the tab you are on.
  func select(_ tab: AppTab) {
    if tab == .add { sheet = .add(.fuel) } else { self.tab = tab }
  }
}
