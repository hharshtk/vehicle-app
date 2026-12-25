import DesignSystem
import SwiftUI
import VehicleCore

/// One vehicle from refill to refill, with everything else it needed on the way.
struct JourneyView: View {
  @Environment(GarageModel.self) private var model
  let journey: Journey
  let vehicle: Vehicle
  /// Rows then also show the station or shop, so it is clear why they were found.
  let isSearching: Bool
  /// The drives that show everything, by the refill at their end.
  @State private var opened: Set<UUID> = []

  /// Where no drive shows the odometer, the refills do.
  private var showsPlaces: Bool { isSearching || !journey.rows.contains { if case .leg = $0.content { true } else { false } } }

  var body: some View {
    let showsPlaces = showsPlaces
    List {
      if model.vehicle(vehicle.id)?.analysis.mileage.availability == .notSeparable {
        Text("Two fuels share one odometer, so the efficiency of each tank cannot be measured.")
          .font(.footnote)
          .foregroundStyle(Palette.textSecondary.color)
          .plainRow()
          .listRowSeparator(.hidden)
      }
      ForEach(journey.rows) { JourneyRow(row: $0, vehicle: vehicle, showsPlaces: showsPlaces, opened: $opened) }
    }
    .listStyle(.plain)
    .environment(\.defaultMinListRowHeight, 0)
    .garageForm()
    .haptic(.selection, trigger: opened)
  }
}

private struct JourneyRow: View {
  let row: Journey.Row
  let vehicle: Vehicle
  let showsPlaces: Bool
  @Binding var opened: Set<UUID>

  var body: some View {
    Group {
      switch row.content {
      case .month(let month): MonthStop(month: month, vehicle: vehicle, above: row.above, below: row.below)
      case .refill(let entry):
        EntryButton(item: .energy(entry)) {
          RefillStop(entry: entry, vehicle: vehicle, showsPlace: showsPlaces, above: row.above, below: row.below)
        }
      case .leg(let leg): LegStop(leg: leg, vehicle: vehicle, above: row.above, below: row.below, isOpen: isOpen)
      case .event(let item): EntryButton(item: item) { EventStop(item: item, showsPlace: showsPlaces, above: row.above, below: row.below) }
      case .start(let odometer, let moment): StartStop(odometer: odometer, moment: moment, above: row.above)
      }
    }
    .monospacedDigit()
    .listRowBackground(Color.clear)
    .listRowSeparator(.hidden)
    // No space between rows, or the line would have holes.
    .listRowInsets(EdgeInsets(top: 0, leading: Spacing.margin, bottom: 0, trailing: Spacing.margin))
  }

  private var isOpen: Binding<Bool> {
    guard case .leg(let refill) = row.id else { return .constant(false) }
    return Binding { opened.contains(refill) } set: { if $0 { opened.insert(refill) } else { opened.remove(refill) } }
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

/// A chapter of the story: its name, and what it came to in one line.
private struct MonthStop: View {
  @Environment(GarageModel.self) private var model
  let month: Journey.Month
  let vehicle: Vehicle
  let above: Journey.Line?
  let below: Journey.Line?

  var body: some View {
    let isThisYear = month.start.year == model.context.today.year
    let summary = JourneyText.summary(month, vehicle: vehicle, format: model.format)
    JourneyStop(above: above, below: below, top: above == nil ? Spacing.xxs : Spacing.m, bottom: Spacing.xs) {
      NoMark()
    } content: {
      VStack(alignment: .leading, spacing: 1) {
        Text(isThisYear ? model.format.monthName(month.start) : model.format.month(month.start))
          .font(.title3.weight(.bold))
          .foregroundStyle(Palette.textPrimary.color)
        if !summary.isEmpty { Text(summary).font(.footnote).foregroundStyle(Palette.textSecondary.color) }
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isHeader)
  }
}

/// A milestone in two lines: what was paid for how much. A tap opens the entry with everything else.
private struct RefillStop: View {
  @Environment(GarageModel.self) private var model
  let entry: EnergyEntry
  let vehicle: Vehicle
  let showsPlace: Bool
  let above: Journey.Line?
  let below: Journey.Line?

  var body: some View {
    let day = model.format.day(entry.moment.localDate, today: model.context.today)
    let (title, remark) = (model.title(.energy(entry)), JourneyText.remark(entry, vehicle: vehicle))
    let odometer = JourneyFigure(name: String(localized: "Odometer"), value: model.format.distance(entry.odometer))
    JourneyStop(above: above, below: below) {
      JourneyMark(kind: entry.isFull ? .refill : .partialRefill, symbol: model.style(.energy(entry)).symbol)
    } content: {
      VStack(alignment: .leading, spacing: 2) {
        AdaptiveRow(spacing: Spacing.xs, alignment: .firstTextBaseline) {
          Text(title).font(.headline).foregroundStyle(Palette.textPrimary.color)
          if !remark.isEmpty { Text(remark).font(.footnote.weight(.semibold)).foregroundStyle(Palette.fuel.color) }
          Spacer(minLength: 0)
          Text(day).font(.footnote).foregroundStyle(Palette.textSecondary.color)
        }
        ViewThatFits(in: .horizontal) {
          HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            paid.fixedSize()
            Spacer(minLength: 0)
            price.fixedSize()
          }
          VStack(alignment: .leading, spacing: 2) {
            paid
            price
          }
        }
        if showsPlace {
          Text([odometer.spoken, entry.station].filter { !$0.isEmpty }.joined(separator: " · "))
            .font(.footnote)
            .foregroundStyle(Palette.textSecondary.color)
        }
      }
      .alignmentGuide(.journeyMark) { showsPlace ? $0[.top] + 22 : $0[VerticalAlignment.center] }
    }
    .contentShape(.rect)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      ([title, vehicle.secondaryEnergy == nil ? "" : entry.source.name, JourneyText.level(entry), day]
        + (JourneyText.figures(entry, vehicle: vehicle, format: model.format) + [odometer]).map(\.spoken) + [entry.station])
        .filter { !$0.isEmpty }.joined(separator: ", "))
  }

  private var paid: some View {
    Text(
      "\(Text(model.format.money(entry.total)).fontWeight(.semibold).foregroundStyle(Palette.textPrimary.color)) \(JourneyText.bought(entry, format: model.format))"
    )
    .font(.subheadline)
    .foregroundStyle(Palette.textPrimary.color)
  }

  private var price: some View {
    Text(JourneyText.price(entry, format: model.format)).font(.footnote).foregroundStyle(Palette.textSecondary.color)
  }
}

/// The way to the fill-up above. How far, the odometer moving on, and one line on efficiency. A tap opens the rest.
private struct LegStop: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let leg: Journey.Leg
  let vehicle: Vehicle
  let above: Journey.Line?
  let below: Journey.Line?
  @Binding var isOpen: Bool

  var body: some View {
    let text = JourneyText(leg, vehicle: vehicle, format: model.format)
    if text.hasDetails {
      Button {
        withAnimation(Motion.move.animation(reduceMotion: reduceMotion)) { isOpen.toggle() }
      } label: {
        row(text)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(text.spoken)
      .accessibilityHint(isOpen ? "Hides the details" : "Shows the details")
    } else {
      row(text).accessibilityElement(children: .ignore).accessibilityLabel(text.spoken)
    }
  }

  private func row(_ text: JourneyText) -> some View {
    JourneyStop(above: above, below: below, top: Spacing.xs, bottom: Spacing.s) {
      JourneyMark(kind: .drive, symbol: vehicle.bodyType.driveSymbol)
    } content: {
      VStack(alignment: .leading, spacing: 3) {
        headline(text).alignmentGuide(.journeyMark) { $0[VerticalAlignment.center] }
        if let odometer = text.odometer { OdometerRoute(odometer: odometer, isBroken: above == .broken) }
        if isOpen { details(text).transition(.opacity) } else { summary(text).transition(.opacity) }
      }
    }
    .contentShape(.rect)
  }

  private func headline(_ text: JourneyText) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
      AdaptiveRow(spacing: Spacing.xxs, alignment: .firstTextBaseline) {
        if let distance = text.distance {
          Text(distance).font(.title3.weight(.bold)).foregroundStyle(Palette.distance.color)
        } else {
          Text(text.title).font(.headline).foregroundStyle(Palette.textPrimary.color)
        }
        Text(text.time).font(.subheadline).foregroundStyle(Palette.textSecondary.color)
      }
      Spacer(minLength: 0)
      if text.hasDetails {
        Image(systemName: "chevron.down")
          .font(.caption.weight(.semibold))
          .foregroundStyle(Palette.textSecondary.color)
          .rotationEffect(.degrees(isOpen ? 180 : 0))
      }
    }
  }

  @ViewBuilder private func summary(_ text: JourneyText) -> some View {
    switch text.summary {
    case .efficiency(let figure):
      AdaptiveRow(spacing: Spacing.xs, alignment: .firstTextBaseline) {
        Text("\(figure.name) \(Text(figure.value).fontWeight(.semibold).foregroundStyle(Palette.textPrimary.color))")
          .foregroundStyle(Palette.textSecondary.color)
        if let change = text.change { trend(change.short, isBetter: change.isBetter) }
      }
      .font(.footnote)
    case .unknown(let reason): Text(reason).font(.footnote).foregroundStyle(Palette.textSecondary.color)
    case nil: EmptyView()
    }
  }

  private func details(_ text: JourneyText) -> some View {
    VStack(alignment: .leading, spacing: Spacing.xs) {
      if !text.figures.isEmpty { JourneyFigures(figures: text.figures) }
      if let change = text.change { trend(change.text, isBetter: change.isBetter) }
      if let note = text.note { line(note, "info.circle").foregroundStyle(Palette.textSecondary.color) }
    }
    .font(.footnote)
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(Spacing.s)
    .background(Palette.distance.color.opacity(Palette.tint), in: .rect(cornerRadius: Radius.control))
    .padding(.top, Spacing.xxs)
  }

  private func trend(_ text: String, isBetter: Bool) -> some View {
    line(text, isBetter ? "arrow.up.right" : "arrow.down.right")
      .fontWeight(.medium)
      .foregroundStyle(isBetter ? Palette.good.color : Palette.textPrimary.color)
  }

  private func line(_ text: String, _ symbol: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: Spacing.xxs) {
      Image(systemName: symbol)
      Text(text)
    }
  }
}

/// Insurance, a service or a toll: a small mark and one line, so it never competes with the drive around it.
private struct EventStop: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dynamicTypeSize) private var size
  let item: LogItem
  let showsPlace: Bool
  let above: Journey.Line?
  let below: Journey.Line?

  var body: some View {
    let isLarge = size.isAccessibilitySize
    let isReading = item.amount == nil
    let (title, value) = (model.title(item), model.value(item))
    let day = model.format.day(item.moment.localDate, today: model.context.today)
    JourneyStop(above: above, below: below, top: 0, bottom: 0) {
      JourneyMark(kind: isReading ? .other : .expense, symbol: model.style(item).symbol)
    } content: {
      AdaptiveRow(spacing: isLarge ? 0 : Spacing.xs, alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 1) {
          Text(title).font(.subheadline).foregroundStyle(Palette.textPrimary.color)
          if showsPlace && !place.isEmpty { Text(place).font(.footnote).foregroundStyle(Palette.textSecondary.color) }
        }
        .lineLimit(isLarge ? nil : 1)
        Text(day).font(.footnote).foregroundStyle(Palette.textSecondary.color).layoutPriority(1)
        Spacer(minLength: 0)
        Text(value)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(isReading ? Palette.textPrimary.color : Palette.expense.color)
          .layoutPriority(2)
      }
      .padding(.vertical, isLarge ? Spacing.xs : 0)
      .frame(minHeight: minimumTouchTarget)
    }
    .contentShape(.rect)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel([title, kind == title ? "" : kind, day, place, value].filter { !$0.isEmpty }.joined(separator: ", "))
  }

  private var kind: String { String(localized: model.style(item).name) }

  private var place: String { if case .expense(let expense, _) = item { expense.vendor } else { "" } }
}

private struct StartStop: View {
  @Environment(GarageModel.self) private var model
  let odometer: Distance
  let moment: Moment
  let above: Journey.Line?

  var body: some View {
    JourneyStop(above: above, below: nil, top: Spacing.xs, bottom: Spacing.xl) {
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
