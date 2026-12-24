import DesignSystem
import Foundation
import VehicleCore

/// Puts a due item into words: "Insurance", "Ends in 12 days".
@MainActor
struct DueText {
  let title: String
  /// "Ends in 12 days", "3 days late", "In 20 days, estimated · about 1,200 km left".
  let when: String
  let style: CategoryStyle

  init(_ item: DueItem, _ model: GarageModel) {
    let format = model.format
    var parts: [String?]
    switch item.subject {
    case .service(let plan, let forecast):
      title = plan.name
      style = .expense(.service)
      let unit = model.vehicle(plan.vehicleID)?.vehicle.distanceUnit ?? .kilometers
      var day = item.daysLeft.map(Self.days)
      if item.isEstimated { day = day.map { String(localized: "\($0), estimated", comment: "A predicted date, such as: in 12 days, estimated") } }
      if forecast.trigger != .date, let left = forecast.remainingKilometers {
        parts =
          left > 0
          ? [day, String(localized: "about \(format.distance(left, in: unit)) left")]
          : [String(localized: "\(format.distance(-left, in: unit)) over")]
      } else {
        parts = [day]
      }
    case .document(let document):
      title = document.name
      style = .expense(document.type.expenseCategory)
      parts = [item.daysLeft.map(Self.ends)]
    case .payment(let payment, let period):
      title = payment.payee
      style = model.style(.expense(payment.category))
      parts = [format.money(period.amount), item.daysLeft.map(Self.days)]
    }
    when = Self.sentence(parts.compactMap(\.self).joined(separator: " · "))
  }

  /// "in 12 days" at the start of a line.
  static func sentence(_ text: String) -> String { text.prefix(1).localizedUppercase + text.dropFirst() }

  static func days(_ count: Int) -> String {
    switch count {
    case 0: String(localized: "today")
    case 1: String(localized: "tomorrow")
    case -1: String(localized: "1 day late")
    case ..<0: String(localized: "\(-count) days late")
    default: String(localized: "in \(count) days")
    }
  }

  static func ends(_ count: Int) -> String {
    switch count {
    case 0: String(localized: "ends today")
    case 1: String(localized: "ends tomorrow")
    case -1: String(localized: "ended yesterday")
    case ..<0: String(localized: "ended \(-count) days ago")
    default: String(localized: "ends in \(count) days")
    }
  }
}
