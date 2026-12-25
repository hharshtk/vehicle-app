import DesignSystem
import Foundation
import VehicleCore

/// Puts a due item into words: "Insurance", "Ends in 12 days".
@MainActor
struct DueText {
  let title: String
  /// "Ends in 12 days", "3 days late", "In 20 days, estimated · about 1,200 km left".
  let when: String
  /// What is left, as the strongest text of a row: "12" with "days", or "Today" on its own.
  let left: (value: String, unit: String)
  /// What `left` does not say yet: "5 Jan", "₹600", "6 Apr, estimated · about 3,543 km left".
  let detail: String
  let style: CategoryStyle

  init(_ item: DueItem, _ model: GarageModel) {
    let format = model.format
    let date = item.dueOn.map { format.day($0, today: model.context.today) }
    var left = item.daysLeft.map(Self.countdown)
    var detail: [String?]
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
      detail = [item.isEstimated ? date.map { String(localized: "\($0), estimated", comment: "A predicted date, such as: in 12 days, estimated") } : date]
      if let remaining = forecast.remainingKilometers, forecast.trigger != .date {
        if remaining <= 0 || left == nil {
          // Too far already, or no date can be estimated yet: the distance is what counts.
          left = (
            format.number(unit.from(kilometers: abs(remaining))),
            remaining <= 0
              ? String(localized: "\(unit.symbol) over", comment: "After a number: 320 km over the service distance")
              : String(localized: "\(unit.symbol) left", comment: "After a number: 320 km left until the service"))
          // An estimated date says nothing more once the distance has passed.
          if remaining <= 0 { detail = [] }
        } else {
          detail.append(String(localized: "about \(format.distance(remaining, in: unit)) left"))
        }
      }
    case .document(let document):
      title = document.name
      style = .expense(document.type.expenseCategory)
      parts = [item.daysLeft.map(Self.ends)]
      detail = [date]
    case .payment(let payment, let period):
      title = payment.payee
      style = model.style(.expense(payment.category))
      parts = [format.money(period.amount), item.daysLeft.map(Self.days)]
      detail = [format.money(period.amount)]
    case .loan(let report, let line):
      title = report.loan.name
      style = .loan
      parts = [format.money(line.payment), item.daysLeft.map(Self.days)]
      detail = [format.money(line.payment)]
    }
    self.left = left ?? ("–", "")
    self.detail = detail.compactMap(\.self).joined(separator: " · ")
    when = Self.sentence(parts.compactMap(\.self).joined(separator: " · "))
  }

  /// "in 12 days" at the start of a line.
  static func sentence(_ text: String) -> String { text.prefix(1).localizedUppercase + text.dropFirst() }

  static func countdown(_ count: Int) -> (value: String, unit: String) {
    switch count {
    case 0: (String(localized: "Today"), "")
    case 1: ("1", String(localized: "day", comment: "After the number 1: 1 day left"))
    case -1: ("1", String(localized: "day late", comment: "After the number 1"))
    case ..<0: (String(-count), String(localized: "days late", comment: "After a number"))
    default: (count.formatted(), String(localized: "days", comment: "After a number: 12 days left"))
    }
  }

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
