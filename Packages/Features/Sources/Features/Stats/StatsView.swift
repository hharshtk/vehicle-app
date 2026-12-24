import DesignSystem
import SwiftUI
import VehicleCore

/// What the entries add up to for one vehicle, each chart with one sentence that says what it shows.
struct StatsView: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  @State private var period = StatsPeriod.year
  /// `nil` until the first one is ready.
  @State private var report: StatsReport?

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
            if let report { StatsPage(snapshot: snapshot, report: report, period: period) }
          }
          .safeAreaBar(edge: .top) { picker }
        } else {
          empty
        }
      }
      .background(Palette.background.color)
      .navigationTitle("Stats")
      .toolbar { if model.vehicles.count > 1 { vehicleMenu } }
    }
    .task(id: Request(vehicle: model.current?.id, period: period, revision: model.revision)) {
      guard let analysis = model.current?.analysis else { return }
      report = await Self.report(analysis, period, model.context.today, model.context.timeZone())
    }
  }

  @concurrent
  private static func report(_ analysis: VehicleAnalysis, _ period: StatsPeriod, _ today: CalendarDate, _ zone: TimeZone) async -> StatsReport {
    StatsReport(analysis, period: period, today: today, timeZone: zone)
  }

  private var picker: some View {
    Picker("Period", selection: $period) {
      ForEach(StatsPeriod.allCases, id: \.self) { Text($0.name) }
    }
    .pickerStyle(.segmented)
    .padding(.horizontal, Spacing.m)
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
      Text("After two full tanks you see your mileage, and after a month where the money goes.")
    } actions: {
      Button("Add first entry") { router.sheet = .add(.fuel) }.buttonStyle(.primary).fixedSize()
    }
  }
}

private struct StatsPage: View {
  @Environment(GarageModel.self) private var model
  let snapshot: VehicleSnapshot
  let report: StatsReport
  let period: StatsPeriod

  private var vehicle: Vehicle { snapshot.vehicle }
  private var words: FindingText { FindingText(vehicle: vehicle, model: model) }

  var body: some View {
    VStack(spacing: Spacing.m) {
      total
      mileage
      if !report.slices.isEmpty {
        ChartCard(title: "Where the money goes", finding: words.text(report.spendFinding)) { SpendChart(slices: report.slices, excluded: report.excluded) }
      }
      cost
      prices
      distance
    }
    .padding(Spacing.m)
    .frame(maxWidth: 640)
    .frame(maxWidth: .infinity)
  }

  // MARK: Cards

  private var total: some View {
    VStack(spacing: Spacing.xxs) {
      Text(spentTitle).font(.subheadline).foregroundStyle(Palette.secondaryText.color)
      Text(model.format.money(report.spend, main: vehicle.currency))
        .font(.heroNumber)
        .minimumScaleFactor(0.5)
        .contentTransition(.numericText())
      Text("over \(model.format.distance(report.kilometers, in: vehicle.distanceUnit))").font(.subheadline).foregroundStyle(Palette.secondaryText.color)
    }
    .multilineTextAlignment(.center)
    .frame(maxWidth: .infinity)
    .padding(.vertical, Spacing.xs)
    .accessibilityElement(children: .combine)
  }

  private var spentTitle: LocalizedStringKey {
    switch period {
    case .month: "Spent this month"
    case .quarter: "Spent in 3 months"
    case .year: "Spent in 12 months"
    case .all: "Spent since the start"
    }
  }

  @ViewBuilder private var mileage: some View {
    switch snapshot.analysis.mileage.availability {
    case .notSeparable:
      ChartCard(title: "Mileage", finding: String(localized: "Two fuels share one odometer, so cost is the honest measure.")) { EmptyView() }
    case .needsFullFills(let count):
      ChartCard(title: "Mileage", finding: count == 1 ? String(localized: "One more full tank to see your mileage.") : String(localized: "Two full tanks to see your mileage.")) {
        EmptyView()
      }
    case .ready:
      ChartCard(title: "Mileage", finding: words.text(report.mileageFinding)) {
        if report.tanks.count >= 3 {
          MileageChart(report: report, vehicle: vehicle)
        } else {
          NeedsMore(count: report.tanks.count, wanted: 3, text: "Three tanks in this period draw the trend.")
        }
      }
    }
  }

  @ViewBuilder private var cost: some View {
    if let running = report.runningCost {
      ChartCard(title: vehicle.distanceUnit == .miles ? "Cost per mile" : "Cost per kilometre", finding: words.text(report.costFinding)) {
        CostSplit(running: running, energy: report.energyCost, vehicle: vehicle)
      }
    }
  }

  private var prices: some View {
    let source = vehicle.primaryEnergy
    let prices = report.prices.filter { $0.source == source }
    return ChartCard(title: "\(vehicle.quantityUnit(for: source).priceLabel)", finding: words.text(report.priceFinding)) {
      if prices.count >= 3 {
        PriceChart(prices: prices, vehicle: vehicle)
      } else {
        NeedsMore(count: prices.count, wanted: 3, text: "Three fill-ups in this period show how the price moves.")
      }
    }
  }

  private var distance: some View {
    ChartCard(title: "Distance per month", finding: words.text(report.distanceFinding)) {
      if report.months.count >= 3 {
        DistanceChart(months: report.months, vehicle: vehicle)
      } else {
        NeedsMore(count: report.months.count, wanted: 3, text: "Three months show how much you drive.")
      }
    }
  }
}

struct ChartCard<Content: View>: View {
  let title: LocalizedStringKey
  let finding: String?
  @ViewBuilder let content: Content

  var body: some View {
    Card {
      VStack(alignment: .leading, spacing: Spacing.s) {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
          Text(title).font(.footnote).foregroundStyle(Palette.secondaryText.color)
          if let finding { Text(finding).font(.headline) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        content
      }
    }
  }
}

/// What a chart is still waiting for, with one dot per entry it has.
private struct NeedsMore: View {
  let count: Int
  let wanted: Int
  let text: LocalizedStringKey

  var body: some View {
    HStack(spacing: Spacing.s) {
      HStack(spacing: Spacing.xxs) {
        ForEach(0..<wanted, id: \.self) { index in
          Circle().fill(index < count ? AnyShapeStyle(.tint) : AnyShapeStyle(Palette.secondaryText.color.opacity(0.25))).frame(width: 10, height: 10)
        }
      }
      .accessibilityHidden(true)
      Text(text).font(.subheadline).foregroundStyle(Palette.secondaryText.color)
    }
    .accessibilityElement(children: .combine)
    .accessibilityValue("\(count) of \(wanted)")
  }
}
