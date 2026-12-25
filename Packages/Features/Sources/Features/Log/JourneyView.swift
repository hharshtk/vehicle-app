import DesignSystem
import SwiftUI
import VehicleCore

/// One vehicle from refill to refill, with everything else it needed on the way.
struct JourneyView: View {
  @Environment(GarageModel.self) private var model
  let journey: Journey
  let vehicle: Vehicle

  var body: some View {
    List {
      if model.vehicle(vehicle.id)?.analysis.mileage.availability == .notSeparable {
        Text("Two fuels share one odometer, so the efficiency of each tank cannot be measured.")
          .font(.footnote)
          .foregroundStyle(Palette.textSecondary.color)
          .plainRow()
          .listRowSeparator(.hidden)
      }
      ForEach(journey.rows) { JourneyRow(row: $0, vehicle: vehicle) }
    }
    .listStyle(.plain)
    .environment(\.defaultMinListRowHeight, 0)
    .garageForm()
  }
}

private struct JourneyRow: View {
  let row: Journey.Row
  let vehicle: Vehicle

  var body: some View {
    Group {
      switch row.content {
      case .refill(let entry): EntryButton(item: .energy(entry)) { RefillStop(entry: entry, vehicle: vehicle, above: row.above, below: row.below) }
      case .leg(let leg): LegStop(leg: leg, vehicle: vehicle, above: row.above, below: row.below)
      case .event(let item): EntryButton(item: item) { EventStop(item: item, above: row.above, below: row.below) }
      case .start(let odometer, let moment): StartStop(odometer: odometer, moment: moment, above: row.above)
      }
    }
    .monospacedDigit()
    .listRowBackground(Color.clear)
    .listRowSeparator(.hidden)
    // No space between rows, or the line would have holes.
    .listRowInsets(EdgeInsets(top: 0, leading: Spacing.margin, bottom: 0, trailing: Spacing.margin))
  }
}

/// Opens an entry, and has the same swipe actions as the raw log.
struct EntryButton<Label: View>: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  let item: LogItem
  /// Whether the row goes at once, before the entry is deleted. Only where nothing else goes with it: a refill takes its
  /// leg along, and the list crashes when a row it already removed is not the only one.
  var leavesAtOnce = false
  @ViewBuilder let label: Label

  var body: some View {
    Button { router.sheet = .detail(item) } label: { label }
      .buttonStyle(.plain)
      .zoomSource(ZoomID(tab: .log, item: item.id.uuidString))
      .swipeActions(edge: .trailing) {
        Button("Delete", systemImage: "trash", role: leavesAtOnce ? .destructive : nil) { Task { await model.delete(item) } }.tint(Palette.critical.color)
        Button("Edit", systemImage: "pencil") { router.sheet = .edit(item) }.tint(Palette.textSecondary.color)
      }
  }
}

// MARK: Rows

/// A milestone: what was paid, for how much fuel, at which price and reading.
private struct RefillStop: View {
  @Environment(GarageModel.self) private var model
  let entry: EnergyEntry
  let vehicle: Vehicle
  let above: Journey.Line?
  let below: Journey.Line?

  var body: some View {
    let day = model.format.day(entry.moment.localDate, today: model.context.today)
    let (title, level) = (model.title(.energy(entry)), JourneyText.level(entry))
    let figures = JourneyText.figures(entry, vehicle: vehicle, format: model.format)
    let odometer = JourneyFigure(name: String(localized: "Odometer"), value: model.format.distance(entry.odometer))
    JourneyStop(above: above, below: below, top: Spacing.s, bottom: Spacing.s) {
      JourneyMark(kind: entry.isFull ? .refill : .partialRefill, symbol: model.style(.energy(entry)).symbol)
    } content: {
      VStack(alignment: .leading, spacing: Spacing.xs) {
        AdaptiveRow(spacing: Spacing.xs, alignment: .firstTextBaseline) {
          Text(title).font(.headline).foregroundStyle(Palette.textPrimary.color)
            .alignmentGuide(.journeyMark) { $0[VerticalAlignment.center] }
          Text(level).font(.subheadline.weight(.medium)).foregroundStyle(Palette.fuel.color)
          Spacer(minLength: 0)
          Text(day).font(.subheadline).foregroundStyle(Palette.textSecondary.color)
        }
        JourneyFigures(figures: figures)
        Text([odometer.spoken, entry.station].filter { !$0.isEmpty }.joined(separator: " · "))
          .font(.footnote)
          .foregroundStyle(Palette.textSecondary.color)
      }
    }
    .contentShape(.rect)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(([title, level, day] + (figures + [odometer]).map(\.spoken) + [entry.station]).filter { !$0.isEmpty }.joined(separator: ", "))
  }
}

/// The way to the fill-up above: how far first, then what it took. The only tinted surface on the page.
private struct LegStop: View {
  @Environment(GarageModel.self) private var model
  let leg: Journey.Leg
  let vehicle: Vehicle
  let above: Journey.Line?
  let below: Journey.Line?

  var body: some View {
    let text = JourneyText(leg, vehicle: vehicle, format: model.format)
    JourneyStop(above: above, below: below, top: Spacing.xxs, bottom: Spacing.s) {
      JourneyMark(kind: .drive, symbol: vehicle.bodyType.driveSymbol)
    } content: {
      VStack(alignment: .leading, spacing: Spacing.xs) {
        VStack(alignment: .leading, spacing: 0) {
          Text(text.title).font(.caption).foregroundStyle(Palette.textSecondary.color)
          AdaptiveRow(spacing: Spacing.xs, alignment: .firstTextBaseline) {
            if let distance = text.distance {
              Text(distance).font(.title2.weight(.semibold)).foregroundStyle(Palette.distance.color)
            }
            Text(text.time).font(text.distance == nil ? .headline : .subheadline).foregroundStyle(Palette.textPrimary.color)
          }
        }
        if !text.figures.isEmpty { JourneyFigures(figures: text.figures) }
        if let change = text.change {
          line(change.text, change.isBetter ? "arrow.up.right" : "arrow.down.right")
            .fontWeight(.medium)
            .foregroundStyle(change.isBetter ? Palette.good.color : Palette.textPrimary.color)
        }
        if let note = text.note { line(note, "info.circle").foregroundStyle(Palette.textSecondary.color) }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(Spacing.s)
      .background(Palette.distance.color.opacity(Palette.tint), in: .rect(cornerRadius: Radius.control))
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(text.spoken)
  }

  private func line(_ text: String, _ symbol: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: Spacing.xxs) {
      Image(systemName: symbol)
      Text(text)
    }
    .font(.footnote)
  }
}

/// Insurance, a service or a toll: a small mark and one amount, so it never competes with the drive around it.
private struct EventStop: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dynamicTypeSize) private var size
  let item: LogItem
  let above: Journey.Line?
  let below: Journey.Line?

  var body: some View {
    let isLarge = size.isAccessibilitySize
    let isReading = item.amount == nil
    let (title, value) = (model.title(item), model.value(item))
    let name = isReading ? String(localized: "Reading", comment: "Of the odometer") : String(localized: "Paid", comment: "Label of an amount")
    JourneyStop(above: above, below: below, top: Spacing.xs, bottom: Spacing.xs) {
      JourneyMark(kind: isReading ? .other : .expense, symbol: model.style(item).symbol)
    } content: {
      AdaptiveRow(spacing: isLarge ? Spacing.xxs : Spacing.s, alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 1) {
          Text(title).font(.subheadline.weight(.medium)).foregroundStyle(Palette.textPrimary.color)
          Text(details(title)).font(.caption).foregroundStyle(Palette.textSecondary.color)
        }
        .lineLimit(isLarge ? nil : 1)
        Spacer(minLength: 0)
        VStack(alignment: isLarge ? .leading : .trailing, spacing: 1) {
          Text(value).font(.subheadline.weight(.semibold)).foregroundStyle(isReading ? Palette.textPrimary.color : Palette.expense.color)
          Text(name).font(.caption).foregroundStyle(Palette.textSecondary.color)
        }
        .layoutPriority(1)
      }
      .frame(minHeight: minimumTouchTarget - Spacing.m)
    }
    .contentShape(.rect)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel([title, details(title), "\(name) \(value)"].joined(separator: ", "))
  }

  /// The kind of expense when the title does not say it, the day, and where.
  private func details(_ title: String) -> String {
    var parts = [model.format.day(item.moment.localDate, today: model.context.today)]
    if case .expense(let expense, _) = item {
      let kind = String(localized: model.style(item).name)
      if kind != title { parts.insert(kind, at: 0) }
      if !expense.vendor.isEmpty { parts.append(expense.vendor) }
    }
    return parts.joined(separator: " · ")
  }
}

private struct StartStop: View {
  @Environment(GarageModel.self) private var model
  let odometer: Distance
  let moment: Moment
  let above: Journey.Line?

  var body: some View {
    JourneyStop(above: above, below: nil, bottom: Spacing.xl) {
      JourneyMark(kind: .other, symbol: "flag.fill")
    } content: {
      VStack(alignment: .leading, spacing: 1) {
        Text("Your journey starts").font(.subheadline.weight(.medium)).foregroundStyle(Palette.textPrimary.color)
        Text("\(model.format.day(moment.localDate, today: model.context.today)) · Odometer \(model.format.distance(odometer))")
          .font(.caption)
          .foregroundStyle(Palette.textSecondary.color)
      }
    }
    .accessibilityElement(children: .combine)
  }
}

extension BodyType {
  /// The vehicle on its way.
  fileprivate var driveSymbol: String {
    switch self {
    case .motorcycle: "motorcycle.fill"
    case .scooter: "moped.fill"
    default: "car.fill"
    }
  }
}
