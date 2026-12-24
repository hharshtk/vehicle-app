import Charts
import DesignSystem
import SwiftUI
import VehicleCore

// Drawing needs `Double`. Every number that is read comes from `Format` and the exact values.
extension Decimal {
  fileprivate var plotted: Double { NSDecimalNumber(decimal: self).doubleValue }
}

/// Grid and labels stay quiet, so the data is the loudest thing.
@AxisContentBuilder
private func quietAxis(_ label: @escaping (Double) -> String) -> some AxisContent {
  AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
    AxisGridLine().foregroundStyle(Palette.hairline)
    if let number = value.as(Double.self) {
      AxisValueLabel { Text(label(number)).foregroundStyle(Palette.secondaryText.color) }
    }
  }
}

@AxisContentBuilder
private func dateAxis(_ locale: Locale) -> some AxisContent {
  AxisMarks(values: .automatic(desiredCount: 4)) { value in
    if let date = value.as(Date.self) {
      AxisValueLabel { Text(date, format: .dateTime.month(.abbreviated).day().locale(locale)).foregroundStyle(Palette.secondaryText.color) }
    }
  }
}

/// At most six names, each one under the middle of its own bar.
@AxisContentBuilder
private func stepAxis(_ steps: [CalendarDate], label: @escaping (CalendarDate) -> String) -> some AxisContent {
  let every = max(1, (steps.count + 5) / 6)
  // A centred label sits halfway to the next label, so the steps without a name have an empty one.
  AxisMarks(values: steps.map { $0.start(in: .gmt) }) { value in
    AxisValueLabel(centered: true, collisionResolution: .disabled) {
      if let date = value.as(Date.self) {
        Text(value.index % every == 0 ? label(CalendarDate(date, in: .gmt)) : "").foregroundStyle(Palette.secondaryText.color).fixedSize()
      }
    }
  }
}

/// What a finger on a chart reads.
private struct Callout: View {
  let value: String
  let detail: String

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(value).font(.subheadline.weight(.semibold)).monospacedDigit()
      Text(detail).font(.footnote).foregroundStyle(Palette.secondaryText.color)
    }
    .padding(.horizontal, Spacing.s)
    .padding(.vertical, Spacing.xs)
    .background(Palette.raised.color, in: .rect(cornerRadius: Radius.control))
  }
}

extension View {
  /// Words inside a plot stop growing before they cover it. The sentence above and the figures below keep growing.
  fileprivate func plotText() -> some View { dynamicTypeSize(...DynamicTypeSize.xxxLarge) }
}

// MARK: Mileage

struct MileageChart: View {
  @Environment(GarageModel.self) private var model
  @State private var selected: Date?
  let report: StatsReport
  let vehicle: Vehicle

  private struct Tank: Identifiable {
    let id: UUID
    let date: Date
    let value: Decimal
    let segment: MileageSegment
  }

  var body: some View {
    let unit = vehicle.economyUnit
    let tanks = report.tanks.compactMap { segment -> Tank? in
      segment.economy?.value(in: unit).map { Tank(id: segment.endEntryID, date: segment.endedAt.date, value: $0, segment: segment) }
    }
    let average = report.average?.value(in: unit)
    let values = tanks.map(\.value.plotted) + (average.map { [$0.plotted] } ?? [])
    let (low, high) = (values.min() ?? 0, values.max() ?? 1)
    let room = max((high - low) * 0.22, high * 0.02)

    VStack(alignment: .leading, spacing: Spacing.s) {
      Chart {
        if let average {
          RuleMark(y: .value("Average", average.plotted))
            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            .foregroundStyle(Palette.secondaryText.color)
        }
        ForEach(tanks) { tank in
          LineMark(x: .value("Date", tank.date), y: .value("Mileage", tank.value.plotted))
            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            .foregroundStyle(Palette.quietData.color)
        }
        ForEach(tanks) { tank in
          if let mark = mark(tank) {
            PointMark(x: .value("Date", tank.date), y: .value("Mileage", tank.value.plotted))
              .symbol {
                Image(systemName: mark.symbol)
                  .font(.footnote.bold())
                  .foregroundStyle(Palette.canvas.color, Palette.textSecondary.color)
                  .background(Palette.canvas.color, in: .circle.inset(by: -2))
              }
          }
        }
        if let tank = nearest(tanks) {
          RuleMark(x: .value("Date", tank.date))
            .lineStyle(StrokeStyle(lineWidth: 1))
            .foregroundStyle(Palette.secondaryText.color)
            .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
              Callout(value: model.format.number(tank.value, 1...1) + " " + unit.symbol, detail: detail(tank))
            }
        }
        // The sentence above is about the last tank, until a finger picks another.
        if let tank = nearest(tanks) ?? tanks.last {
          PointMark(x: .value("Date", tank.date), y: .value("Mileage", tank.value.plotted)).symbolSize(90).foregroundStyle(Palette.data.color)
        }
      }
      .chartYScale(domain: (low - room)...(high + room))
      .chartYAxis { quietAxis { model.format.number(Decimal($0), 0...1) } }
      .chartXAxis { dateAxis(model.context.locale) }
      .chartXSelection(value: $selected)
      .hapticWhileScrubbing(nearest(tanks)?.id)
      .frame(height: 190)
      .plotText()
      .accessibilityLabel("Mileage of each tank")

      AdaptiveRow(spacing: Spacing.s) {
        figure("Best", report.best) { Image(systemName: "arrow.up.circle.fill").imageScale(.small) }
        figure("Worst", report.worst) { Image(systemName: "arrow.down.circle.fill").imageScale(.small) }
        if let average {
          ChartFigure("Average", model.format.number(average, 1...1), String(localized: "all tanks")) { DashMark() }
        }
      }
      if unit.lowerIsBetter {
        Text("Lower is better in \(unit.symbol).").font(.footnote).foregroundStyle(Palette.secondaryText.color)
      }
    }
  }

  private func mark(_ tank: Tank) -> (symbol: String, name: String)? {
    if tank.id == report.best?.endEntryID { return ("arrow.up.circle.fill", String(localized: "Best")) }
    if tank.id == report.worst?.endEntryID { return ("arrow.down.circle.fill", String(localized: "Worst")) }
    return nil
  }

  private func nearest(_ tanks: [Tank]) -> Tank? {
    selected.flatMap { date in tanks.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) } }
  }

  private func detail(_ tank: Tank) -> String {
    let day = model.format.day(tank.segment.endedAt.localDate, today: model.context.today)
    return "\(day) · \(model.format.distance(tank.segment.kilometers, in: vehicle.distanceUnit))"
  }

  private func figure(_ title: LocalizedStringKey, _ segment: MileageSegment?, @ViewBuilder mark: () -> some View) -> some View {
    ChartFigure(
      title, segment?.economy.flatMap { model.format.economyValue($0, in: vehicle.economyUnit) } ?? "–",
      segment.map { model.format.day($0.endedAt.localDate, today: model.context.today) } ?? "", mark: mark)
  }
}

/// A number under a chart, with the mark that shows where it is in the chart.
private struct ChartFigure<Mark: View>: View {
  let title: LocalizedStringKey
  let value: String
  let detail: String
  let mark: Mark

  init(_ title: LocalizedStringKey, _ value: String, _ detail: String, @ViewBuilder mark: () -> Mark) {
    self.title = title
    self.value = value
    self.detail = detail
    self.mark = mark()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: Spacing.xxs) {
        mark
        Text(title)
      }
      .font(.footnote)
      .foregroundStyle(Palette.secondaryText.color)
      Text(value).font(.headline).monospacedDigit()
      Text(detail).font(.footnote).foregroundStyle(Palette.secondaryText.color)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

/// The same dashes as the average line, so the number and the line belong together.
private struct DashMark: View {
  var body: some View {
    Path { path in
      path.move(to: CGPoint(x: 0, y: 1))
      path.addLine(to: CGPoint(x: 16, y: 1))
    }
    .stroke(Palette.secondaryText.color, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
    .frame(width: 16, height: 2)
    .accessibilityHidden(true)
  }
}

// MARK: Spending

/// One bar for each day or month. The highest one stands out, or the one under the finger.
struct SpendingChart: View {
  @Environment(GarageModel.self) private var model
  @State private var selected: Date?
  let spending: SpendTimeline

  var body: some View {
    let unit: Calendar.Component = spending.isDaily ? .day : .month
    let marked = scrubbed ?? spending.highest
    Chart(spending.steps) { step in
      BarMark(
        x: .value("Date", step.start.start(in: .gmt), unit: unit, calendar: .gmt),
        y: .value("Amount", step.amount.amount.plotted), width: .ratio(0.62)
      )
      .clipShape(.rect(topLeadingRadius: 4, topTrailingRadius: 4))
      .foregroundStyle(step == marked ? Palette.data.color : Palette.quietData.color)
      .annotation(position: .top, overflowResolution: .init(x: .fit(to: .plot), y: .disabled)) {
        if step == marked {
          if step == scrubbed {
            Callout(value: model.format.money(step.amount), detail: name(step))
          } else {
            Text(model.format.money(step.amount)).font(.footnote.weight(.semibold)).monospacedDigit()
          }
        }
      }
      .accessibilityLabel(name(step))
      .accessibilityValue(model.format.money(step.amount))
    }
    .chartYScale(domain: 0...((spending.highest?.amount.amount.plotted ?? 1) * 1.3))
    .chartYAxis { quietAxis { model.format.number(Decimal($0)) } }
    .chartXAxis {
      stepAxis(spending.steps.map(\.start)) { spending.isDaily ? $0.day.formatted() : model.format.shortMonth($0) }
    }
    .chartXSelection(value: $selected)
    .hapticWhileScrubbing(scrubbed?.id)
    .frame(height: 190)
    .plotText()
    .accessibilityLabel(spending.isDaily ? "Spending per day" : "Spending per month")
  }

  private var scrubbed: SpendTimeline.Step? {
    guard let selected else { return nil }
    let day = CalendarDate(selected, in: .gmt)
    return spending.steps.first { $0.start == (spending.isDaily ? day : day.startOfMonth) }
  }

  private func name(_ step: SpendTimeline.Step) -> String {
    spending.isDaily ? model.format.day(step.start, today: model.context.today) : model.format.month(step.start)
  }
}

/// Ranked bars, with the largest one picked out. The symbol, the name and the amount say what each one is.
struct SpendChart: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @ScaledMetric(relativeTo: .subheadline) private var iconWidth = 26.0
  @State private var showsAll = false
  let slices: [StatsReport.Slice]
  let excluded: [Money]

  var body: some View {
    let largest = slices.map(\.share).max() ?? 1
    // One hidden row would take as much space as the button.
    let shown = showsAll || slices.count <= 6 ? slices : Array(slices.prefix(5))
    VStack(alignment: .leading, spacing: Spacing.m) {
      ForEach(shown) { slice in
        let style = model.style(slice.kind)
        VStack(alignment: .leading, spacing: Spacing.xs) {
          AdaptiveRow(spacing: Spacing.xs, alignment: .firstTextBaseline) {
            Label { Text(style.name) } icon: { Image(systemName: style.symbol).foregroundStyle(Palette.textSecondary.color) }
              .labelReservedIconWidth(iconWidth)
              .font(.subheadline)
            Spacer(minLength: 0)
            Text(model.format.money(slice.amount)).font(.subheadline.weight(.semibold)).monospacedDigit().layoutPriority(1)
          }
          Capsule()
            .fill(slice.id == slices.first?.id ? Palette.data.color : Palette.quietData.color)
            .frame(height: 8)
            .containerRelativeWidth(slice.share / largest)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(model.format.percent(Decimal(slice.share)))
      }
      if shown.count < slices.count {
        Button {
          withAnimation(Motion.move.animation(reduceMotion: reduceMotion)) { showsAll = true }
        } label: {
          Text("Show all \(slices.count)").frame(maxWidth: .infinity)
        }
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.quiet)
      }
      if !excluded.isEmpty {
        Text("Leaves out \(excluded.map(model.format.money).formatted(.list(type: .and))), because currencies are never mixed.")
          .font(.footnote)
          .foregroundStyle(Palette.secondaryText.color)
      }
    }
  }
}

extension View {
  /// A share of the width that is available, such as for a bar.
  fileprivate func containerRelativeWidth(_ share: Double) -> some View {
    GeometryReader { geometry in
      frame(width: max(geometry.size.width * share, 8), height: geometry.size.height)
    }
    .frame(height: 8)
  }
}

// MARK: Cost per distance

struct CostSplit: View {
  @Environment(GarageModel.self) private var model
  let running: DistanceCost
  let energy: DistanceCost?
  let vehicle: Vehicle

  var body: some View {
    let share = energy.map { min(Double($0.total.minorUnits) / Double(max(running.total.minorUnits, 1)), 1) } ?? 0
    let energyStyle: CategoryStyle = vehicle.primaryEnergy == .electric ? .charge : .fuel
    VStack(alignment: .leading, spacing: Spacing.s) {
      Text(model.format.costPerDistance(running, in: vehicle.distanceUnit)).font(.heroNumber).monospacedDigit().minimumScaleFactor(0.5)
      GeometryReader { geometry in
        HStack(spacing: 2) {
          Capsule().fill(Palette.data.color).frame(width: max((geometry.size.width - 2) * share, 0))
          Capsule().fill(Palette.quietData.color)
        }
      }
      .frame(height: 8)
      .accessibilityHidden(true)
      AdaptiveRow(spacing: Spacing.s) {
        if let energy { part(Text(energyStyle.name), Palette.data.color, energy.per(vehicle.distanceUnit)) }
        part(
          Text("Everything else"), Palette.quietData.color,
          running.per(vehicle.distanceUnit) - (energy?.per(vehicle.distanceUnit) ?? 0))
      }
      if !running.excluded.isEmpty {
        Text("Leaves out \(running.excluded.map(model.format.money).formatted(.list(type: .and)))")
          .font(.footnote)
          .foregroundStyle(Palette.secondaryText.color)
      }
    }
  }

  private func part(_ name: Text, _ color: Color, _ value: Decimal) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
      Circle().fill(color).frame(width: 10, height: 10)
      VStack(alignment: .leading, spacing: 2) {
        name.font(.footnote).foregroundStyle(Palette.secondaryText.color)
        Text(model.format.unitPrice(value.rounded(2), running.total.currency, per: vehicle.distanceUnit.symbol)).font(.headline).monospacedDigit()
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

// MARK: Price

struct PriceChart: View {
  @Environment(GarageModel.self) private var model
  @State private var selected: Date?
  let prices: [StatsReport.Price]
  let vehicle: Vehicle

  var body: some View {
    let values = prices.map(\.perUnit.plotted)
    let (low, high) = (values.min() ?? 0, values.max() ?? 1)
    let room = max((high - low) * 0.25, high * 0.01)
    VStack(alignment: .leading, spacing: Spacing.s) {
      Chart {
        ForEach(prices) { price in
          // The price holds until the next fill-up, so the line moves in steps.
          LineMark(x: .value("Date", price.moment.date), y: .value("Price", price.perUnit.plotted))
            .interpolationMethod(.stepEnd)
            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            .foregroundStyle(Palette.quietData.color)
        }
        if let nearest {
          RuleMark(x: .value("Date", nearest.moment.date))
            .lineStyle(StrokeStyle(lineWidth: 1))
            .foregroundStyle(Palette.secondaryText.color)
            .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
              Callout(value: perUnit(nearest), detail: day(nearest))
            }
        }
        if let marked = nearest ?? prices.last {
          PointMark(x: .value("Date", marked.moment.date), y: .value("Price", marked.perUnit.plotted)).symbolSize(90).foregroundStyle(Palette.data.color)
        }
      }
      .chartYScale(domain: (low - room)...(high + room))
      .chartYAxis { quietAxis { model.format.number(Decimal($0), 0...2) } }
      .chartXAxis { dateAxis(model.context.locale) }
      .chartXSelection(value: $selected)
      .hapticWhileScrubbing(nearest?.id)
      .frame(height: 170)
      .plotText()
      .accessibilityLabel("Price of each fill-up")

      AdaptiveRow(spacing: Spacing.s) {
        if let last = prices.last {
          ChartFigure("Latest", perUnit(last), day(last)) { Circle().fill(Palette.data.color).frame(width: 8, height: 8) }
        }
        if let lowest = prices.min(by: { $0.perUnit < $1.perUnit }) { ChartFigure("Lowest", perUnit(lowest), day(lowest)) {} }
        if let highest = prices.max(by: { $0.perUnit < $1.perUnit }) { ChartFigure("Highest", perUnit(highest), day(highest)) {} }
      }
    }
  }

  private func perUnit(_ price: StatsReport.Price) -> String {
    model.format.unitPrice(price.perUnit.rounded(3), vehicle.currency, per: vehicle.quantityUnit(for: price.source).symbol)
  }

  private func day(_ price: StatsReport.Price) -> String { model.format.day(price.moment.localDate, today: model.context.today) }

  private var nearest: StatsReport.Price? {
    selected.flatMap { date in prices.min { abs($0.moment.date.timeIntervalSince(date)) < abs($1.moment.date.timeIntervalSince(date)) } }
  }
}

// MARK: Distance

struct DistanceChart: View {
  @Environment(GarageModel.self) private var model
  @State private var selected: Date?
  let months: [StatsReport.Month]
  /// The month that the sentence above is about.
  let highlighted: CalendarDate?
  let vehicle: Vehicle

  var body: some View {
    let unit = vehicle.distanceUnit
    Chart(months) { month in
      let isCurrent = month.start == model.context.today.startOfMonth
      BarMark(
        x: .value("Month", month.start.start(in: .gmt), unit: .month, calendar: .gmt),
        y: .value("Distance", unit.from(kilometers: month.kilometers).plotted), width: .ratio(0.62)
      )
      .clipShape(.rect(topLeadingRadius: 4, topTrailingRadius: 4))
      // The current month is not over yet.
      .foregroundStyle((month.start == chosen?.start ? Palette.data.color : Palette.quietData.color).opacity(isCurrent ? 0.5 : 1))
      .annotation(position: .top, overflowResolution: .init(x: .fit(to: .plot), y: .disabled)) {
        if month.start == chosen?.start {
          if month == scrubbed {
            Callout(value: model.format.distance(month.kilometers, in: unit), detail: model.format.month(month.start))
          } else {
            Text(model.format.number(unit.from(kilometers: month.kilometers))).font(.footnote.weight(.semibold)).monospacedDigit()
          }
        }
      }
      .accessibilityLabel(model.format.month(month.start))
      .accessibilityValue(model.format.distance(month.kilometers, in: unit))
    }
    .chartYScale(domain: 0...max(unit.from(kilometers: months.map(\.kilometers).max() ?? 0).plotted * 1.3, 1))
    .chartYAxis { quietAxis { model.format.number(Decimal($0)) } }
    .chartXAxis {
      stepAxis(months.map(\.start), label: model.format.shortMonth)
    }
    .chartXSelection(value: $selected)
    .hapticWhileScrubbing(scrubbed?.id)
    .frame(height: 190)
    .plotText()
    .accessibilityLabel("Distance per month in \(unit.name)")
    if months.contains(where: { $0.start == model.context.today.startOfMonth }) {
      Text("The lighter bar is this month so far.").font(.footnote).foregroundStyle(Palette.secondaryText.color)
    }
  }

  private var scrubbed: StatsReport.Month? {
    guard let selected else { return nil }
    let start = CalendarDate(selected, in: .gmt).startOfMonth
    return months.first { $0.start == start }
  }

  /// The month under the finger, the one in the sentence, or the longest one.
  private var chosen: StatsReport.Month? {
    scrubbed ?? months.first { $0.start == highlighted } ?? months.max { $0.kilometers < $1.kilometers }
  }
}

extension Calendar {
  /// Months are drawn without a time zone, so a chart never shifts one by a day.
  fileprivate static var gmt: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
  }
}
