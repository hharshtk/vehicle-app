import DesignSystem
import SwiftUI
import VehicleCore

/// What the entries add up to for one vehicle, each chart with one sentence that says what it shows.
struct StatsView: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  @State private var period = StatsPeriod.year
  /// `nil` until the first ones are ready.
  @State private var figures: StatsFigures?

  private struct Request: Equatable {
    let vehicle: UUID?
    let period: StatsPeriod
    let revision: Int
  }

  var body: some View {
    NavigationStack {
      Group {
        if let snapshot = model.current, !snapshot.log.isEmpty {
          ScrollView {
            if let figures { StatsPage(snapshot: snapshot, figures: figures) }
          }
          .scrollIndicators(.hidden)
          .safeAreaBar(edge: .top) { picker }
        } else {
          empty
        }
      }
      .background(Palette.background.color)
      .navigationTitle("Stats")
      .toolbarTitleDisplayMode(.inlineLarge)
      .toolbar { if model.vehicles.count > 1 { vehicleMenu } }
    }
    .task(id: Request(vehicle: model.current?.id, period: period, revision: model.revision)) {
      guard let analysis = model.current?.analysis else { return }
      figures = await StatsFigures.make(analysis, period, model.context.today, model.context.timeZone())
    }
  }

  private var picker: some View {
    Picker("Period", selection: $period) {
      ForEach(StatsPeriod.allCases, id: \.self) { Text($0.name) }
    }
    .pickerStyle(.segmented)
    .padding(.horizontal, Spacing.margin)
    .padding(.vertical, Spacing.xs)
    .haptic(.selection, trigger: period)
  }

  private var vehicleMenu: some ToolbarContent {
    ToolbarItem(placement: .topBarTrailing) {
      Menu {
        Picker("Vehicle", selection: Binding { model.current?.id } set: { model.preferences.vehicleOnStage = $0 }) {
          ForEach(model.vehicles) { Text($0.vehicle.name).tag(Optional($0.id)) }
        }
      } label: {
        HStack(spacing: Spacing.xxs) {
          Text(model.current?.vehicle.name ?? "").lineLimit(1)
          Image(systemName: "chevron.up.chevron.down").imageScale(.small)
        }
      }
    }
  }

  private var empty: some View {
    ContentUnavailableView {
      Label("Numbers need entries", systemImage: "chart.xyaxis.line")
    } description: {
      Text("After two full tanks you see your mileage, and after a month where the money goes.").foregroundStyle(Palette.textSecondary.color)
    } actions: {
      Button("Add first entry") { router.sheet = .add(.fuel) }.buttonStyle(.primary).fixedSize()
    }
  }
}

/// Everything the page shows, worked out together and away from the main thread.
private struct StatsFigures: Sendable {
  let period: StatsPeriod
  let report: StatsReport
  let spending: SpendTimeline

  @concurrent
  static func make(_ analysis: VehicleAnalysis, _ period: StatsPeriod, _ today: CalendarDate, _ zone: TimeZone) async -> StatsFigures {
    StatsFigures(
      period: period, report: StatsReport(analysis, period: period, today: today, timeZone: zone),
      spending: SpendTimeline(analysis.history, period: period, today: today))
  }
}

private struct StatsPage: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let snapshot: VehicleSnapshot
  let figures: StatsFigures

  private var vehicle: Vehicle { snapshot.vehicle }
  private var report: StatsReport { figures.report }
  private var words: FindingText { FindingText(vehicle: vehicle, model: model) }

  private var prices: [StatsReport.Price] { report.prices.filter { $0.source == vehicle.primaryEnergy } }

  /// Mileage has a trend when the vehicle has one fuel and the period has enough tanks.
  private var drawsMileage: Bool { snapshot.analysis.mileage.availability == .ready && report.tanks.count >= 3 }

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.xl) {
      total
      if figures.spending.spentCount >= 2 {
        ChartSection(title: figures.spending.isDaily ? "Spending per day" : "Spending per month", finding: words.text(figures.spending)) {
          SpendingChart(spending: figures.spending)
        }
      }
      if drawsMileage {
        ChartSection(title: "Mileage", finding: words.text(report.mileageFinding)) { MileageChart(report: report, vehicle: vehicle) }
      }
      if prices.count >= 3 {
        ChartSection(title: "\(vehicle.quantityUnit(for: vehicle.primaryEnergy).priceLabel)", finding: words.text(report.priceFinding)) {
          PriceChart(prices: prices, vehicle: vehicle)
        }
      }
      if !report.slices.isEmpty {
        ChartSection(title: "Where the money goes", finding: words.text(report.spendFinding)) {
          SpendChart(slices: report.slices, excluded: report.excluded)
        }
      }
      // After the first fill-up alone, nothing counts towards the cost yet.
      if let running = report.runningCost, running.total.minorUnits > 0 {
        ChartSection(title: vehicle.distanceUnit == .miles ? "Cost per mile" : "Cost per kilometre", finding: words.text(report.costFinding)) {
          CostSplit(running: running, energy: report.energyCost, vehicle: vehicle)
        }
      }
      if report.months.count >= 3 {
        ChartSection(title: "Distance per month", finding: words.text(report.distanceFinding)) {
          DistanceChart(months: report.months, highlighted: highlightedMonth, vehicle: vehicle)
        }
      }
      if !missing.isEmpty { MissingList(items: missing) }
      if snapshot.analysis.mileage.availability == .notSeparable {
        Text("Two fuels share one odometer, so cost is the honest measure.").font(.footnote).foregroundStyle(Palette.textSecondary.color)
      }
    }
    .padding(.horizontal, Spacing.margin)
    .padding(.top, Spacing.m)
    .padding(.bottom, Spacing.xl)
    .frame(maxWidth: 640)
    .frame(maxWidth: .infinity)
  }

  // MARK: Parts

  private var total: some View {
    let spent = model.format.money(report.spend, main: vehicle.currency)
    return VStack(alignment: .leading, spacing: 0) {
      Text(spentTitle).font(.subheadline).foregroundStyle(Palette.textSecondary.color)
      Text(spent)
        .heroFigure()
        .lineLimit(1)
        .minimumScaleFactor(0.4)
        .contentTransition(reduceMotion ? .opacity : .numericText())
        .animation(Motion.count.animation(reduceMotion: reduceMotion), value: spent)
      if report.kilometers > 0 {
        Text("over \(model.format.distance(report.kilometers, in: vehicle.distanceUnit))")
          .font(.subheadline)
          .foregroundStyle(Palette.textSecondary.color)
          .monospacedDigit()
      }
    }
    .accessibilityElement(children: .combine)
  }

  private var spentTitle: LocalizedStringKey {
    switch figures.period {
    case .month: "Spent this month"
    case .quarter: "Spent in 3 months"
    case .year: "Spent in 12 months"
    case .all: "Spent since the start"
    }
  }

  /// The month that the sentence above the chart is about.
  private var highlightedMonth: CalendarDate? {
    guard case .distance(let month, _) = report.distanceFinding else { return nil }
    return month
  }

  /// What needs more entries before it can be drawn.
  private var missing: [MissingList.Item] {
    var items: [MissingList.Item] = []
    switch snapshot.analysis.mileage.availability {
    case .notSeparable: break
    case .needsFullFills(let count):
      items.append(.init(have: 2 - count, wanted: 2, text: count == 1 ? "One more full tank to see your mileage." : "Two full tanks to see your mileage."))
    case .ready:
      if !drawsMileage { items.append(.init(have: report.tanks.count, wanted: 3, text: "Three tanks in this period draw the trend.")) }
    }
    if prices.count < 3 { items.append(.init(have: prices.count, wanted: 3, text: "Three fill-ups in this period show how the price moves.")) }
    // One month alone never has more than one, so waiting would not help.
    if figures.period != .month {
      if figures.spending.spentCount < 2 {
        items.append(.init(have: figures.spending.spentCount, wanted: 2, text: "Two months with spending show which one cost more."))
      }
      if report.months.count < 3 { items.append(.init(have: report.months.count, wanted: 3, text: "Three months show how much you drive.")) }
    }
    return items
  }
}

/// A chart straight on the page, under its name and the one thing it says.
private struct ChartSection<Content: View>: View {
  let title: LocalizedStringKey
  let finding: String?
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.m) {
      VStack(alignment: .leading, spacing: Spacing.xxs) {
        Text(title).font(.title3.weight(.semibold))
        if let finding { Text(finding).font(.subheadline).foregroundStyle(Palette.textSecondary.color) }
      }
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.isHeader)
      content
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// Everything that is still waiting for entries, in one short list.
private struct MissingList: View {
  struct Item: Identifiable {
    let have: Int
    let wanted: Int
    let text: LocalizedStringResource
    var id: String { text.key }
  }

  let items: [Item]

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.s) {
      Text("After a few more entries").font(.headline).accessibilityAddTraits(.isHeader)
      ForEach(items) { item in
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
          Text("\(item.have) of \(item.wanted)")
            .fontWeight(.medium)
            .foregroundStyle(Palette.textPrimary.color)
            .monospacedDigit()
            .fixedSize()
          Text(item.text).foregroundStyle(Palette.textSecondary.color)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
      }
    }
    .padding(Spacing.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Palette.surface.color, in: .rect(cornerRadius: Radius.card))
  }
}
