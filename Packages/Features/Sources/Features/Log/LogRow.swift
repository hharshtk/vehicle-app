import DesignSystem
import SwiftUI
import VehicleCore

/// One entry in a list: what, when and how much.
struct LogRow: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dynamicTypeSize) private var size
  let item: LogItem
  var showsVehicle = false

  var body: some View {
    let isLarge = size.isAccessibilitySize
    let layout =
      isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs)) : AnyLayout(HStackLayout(spacing: Spacing.s))
    layout {
      CategoryBadge(model.style(item))
      VStack(alignment: .leading, spacing: 2) {
        Text(model.title(item)).font(.body.weight(.medium)).lineLimit(isLarge ? nil : 1)
        Text(details).font(.footnote).foregroundStyle(Palette.textSecondary.color).lineLimit(isLarge ? nil : 1)
      }
      if !isLarge { Spacer(minLength: Spacing.xs) }
      VStack(alignment: isLarge ? .leading : .trailing, spacing: 2) {
        Text(model.value(item)).font(.body.weight(.semibold)).monospacedDigit()
        if let economy {
          Text(economy).font(.footnote).foregroundStyle(Palette.textSecondary.color).monospacedDigit()
        }
      }
      // The amount is never cut off. The line of detail gives way.
      .fixedSize(horizontal: !isLarge, vertical: false)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .frame(minHeight: minimumTouchTarget)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }

  private var details: String {
    var parts = [model.format.day(item.moment.localDate, today: model.context.today)]
    // Early in the line, because the end is cut off first.
    if showsVehicle, let name = model.vehicle(item.vehicleID)?.vehicle.name { parts.append(name) }
    switch item {
    case .energy(let entry):
      parts.append(model.format.quantity(entry.quantity))
      if !entry.isFull { parts.append(String(localized: "partial", comment: "A fill-up that did not fill the tank")) }
      if !entry.station.isEmpty { parts.append(entry.station) }
    case .expense(let expense, let jobs):
      if !jobs.isEmpty && !expense.title.isEmpty { parts.append(jobs.map(\.name).formatted(.list(type: .and))) }
      if !expense.vendor.isEmpty { parts.append(expense.vendor) }
    case .reading: break
    }
    return parts.joined(separator: " · ")
  }

  private var economy: String? {
    guard let vehicle = model.vehicle(item.vehicleID), let economy = vehicle.economies[item.id] else { return nil }
    return model.format.economy(economy, in: vehicle.vehicle.economyUnit)
  }
}

extension GarageModel {
  /// What was paid, or what the odometer said.
  func value(_ item: LogItem) -> String {
    if let amount = item.amount { return format.money(amount) }
    guard case .reading(let reading) = item else { return "" }
    return switch reading.kind {
    case .manual(let distance): format.distance(distance)
    case .replacement(_, let start): format.distance(start)
    }
  }

  func title(_ item: LogItem) -> String {
    switch item {
    case .energy(let entry): entry.source == .electric ? String(localized: "Charge") : String(localized: "Fill-up")
    case .expense(let expense, let jobs):
      if !expense.title.isEmpty {
        expense.title
      } else if !jobs.isEmpty {
        jobs.map(\.name).formatted(.list(type: .and))
      } else {
        String(localized: style(item).name)
      }
    case .reading(let reading):
      if case .replacement = reading.kind {
        String(localized: "Odometer replaced")
      } else {
        String(localized: "Odometer")
      }
    }
  }
}
