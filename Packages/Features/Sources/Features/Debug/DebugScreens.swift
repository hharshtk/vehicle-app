#if DEBUG
import SwiftUI
import VehicleCore

/// `-scroll 0.5` starts every page halfway down, so a screenshot can show what is below the fold.
struct DebugScroll: ViewModifier {
  private static let share = UserDefaults.standard.object(forKey: "scroll") == nil ? nil : UserDefaults.standard.double(forKey: "scroll")

  func body(content: Content) -> some View {
    if let share = Self.share {
      content.defaultScrollAnchor(UnitPoint(x: 0, y: share))
    } else {
      content
    }
  }
}

extension Router {
  /// Opens a screen from launch arguments, such as `-tab stats -sheet settings`, for screenshots.
  func openFromLaunchArguments(_ model: GarageModel) {
    let arguments = UserDefaults.standard
    switch arguments.string(forKey: "tab") {
    case "log": tab = .log
    case "stats": tab = .stats
    case "due": tab = .due
    default: break
    }
    if let name = arguments.string(forKey: "vehicle"), let vehicle = model.vehicles.first(where: { $0.vehicle.name == name }) {
      model.preferences.vehicleOnStage = vehicle.id
    }
    switch arguments.string(forKey: "sheet") {
    case "fuel": sheet = .add(.fuel)
    case "stations": sheet = .stations
    case "service": sheet = .add(.service)
    case "expense": sheet = .add(.expense)
    case "payment": sheet = .add(.payment)
    case "addLoan": sheet = .add(.loan)
    case "odometer": sheet = .add(.odometer)
    case "settings": sheet = .settings
    case "vehicle": sheet = model.current.map { .vehicle($0.id) }
    case "plate": sheet = model.current.map { .plate($0.id) }
    case "newVehicle": sheet = .newVehicle
    case "loan": sheet = model.current?.loans.first.map { .loan($0.id) }
    case "detail": sheet = model.current?.log.first.map { .detail($0) }
    case "edit": sheet = model.current?.log.first.map { .edit($0) }
    case let name?: sheet = Self.upkeepForm(name, model).map { .upkeep($0) }
    case nil: break
    }
  }

  private static func upkeepForm(_ name: String, _ model: GarageModel) -> UpkeepForm? {
    guard let vehicle = model.current else { return nil }
    let payment = model.contents.payments.first { $0.vehicleID == vehicle.id }
    return switch name {
    case "newDocument": .newDocument(vehicle.vehicle, .insurance)
    case "editDocument": vehicle.documents.first.map { .editDocument($0) }
    case "renew": vehicle.documents.first.map { .renew($0) }
    case "newPlan": .newPlan(vehicle.vehicle)
    case "editPlan": vehicle.analysis.history.servicePlans.first.map { .editPlan($0) }
    case "done": vehicle.analysis.history.servicePlans.first.map { .done($0) }
    case "newPayment": .newPayment(vehicle.vehicle)
    case "editPayment": payment.map { .editPayment($0) }
    case "newLoan": .newLoan(vehicle.vehicle)
    case "editLoan": vehicle.loans.first.map { .editLoan($0) }
    case "payExtra": vehicle.loans.first.map { .payExtra($0, amount: $0.suggestedExtras.last) }
    case "matchBalance": vehicle.loans.first.map { .matchBalance($0) }
    default: nil
    }
  }
}

extension LogView {
  /// `-log raw` opens the plain list.
  static var modeFromLaunchArguments: LogMode { UserDefaults.standard.string(forKey: "log") == "raw" ? .raw : .journey }
}

/// `-open document` shows the details of the first one of its kind.
extension DueView {
  static func openedFromLaunchArguments(_ model: GarageModel) -> [Upkeep] {
    guard let vehicle = model.current else { return [] }
    let upkeep: Upkeep? =
      switch UserDefaults.standard.string(forKey: "open") {
      case "document": vehicle.documents.first.map { .document($0.id) }
      case "plan": vehicle.analysis.history.servicePlans.first.map { .plan($0.id) }
      case "payment": model.contents.payments.first { $0.vehicleID == vehicle.id }.map { .payment($0.id) }
      case "loan": vehicle.loans.first.map { .loan($0.id) }
      case "loanSchedule": vehicle.loans.first.map { .loanSchedule($0.id) }
      default: nil
      }
    return upkeep.map { [$0] } ?? []
  }
}
#endif
