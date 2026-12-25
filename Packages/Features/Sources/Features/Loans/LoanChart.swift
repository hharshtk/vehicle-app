import Charts
import DesignSystem
import SwiftUI
import VehicleCore

/// What is owed, from the first day to the last. A second line shows what an extra payment would do.
struct LoanChart: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var selected: Date?
  let report: LoanReport
  let plan: LoanReport.Plan?

  private struct Dot: Identifiable {
    let line: String
    let on: CalendarDate
    let balance: Money
    let index: Int
    var id: String { "\(line)-\(index)" }
    var date: Date { on.start(in: .gmt) }
  }

  /// Both lines meet today, so the one goes on where the other ends.
  private func dots(_ line: String, of report: LoanReport, isAhead: Bool) -> [Dot] {
    let known = report.points.filter { $0.isAhead == isAhead }.map { ($0.on, $0.balance) }
    // A loan that starts next month has its first day still to come.
    let now = [(max(report.today, report.points.first?.on ?? report.today), report.balance)]
    return (isAhead ? now + known : known + now).enumerated().map { Dot(line: line, on: $1.0, balance: $1.1, index: $0) }
  }

  var body: some View {
    let past = dots("past", of: report, isAhead: false)
    let coming = dots("coming", of: report, isAhead: true)
    let faster = plan.map { dots("faster", of: $0.report, isAhead: true) } ?? []
    let picked = nearest(past + coming)
    Chart {
      ForEach(past) { dot in
        AreaMark(x: .value("Date", dot.date), y: .value("Left", dot.balance.amount.plotted), series: .value("Line", dot.line))
          .foregroundStyle(Palette.data.color.opacity(Palette.tint * 2))
        LineMark(x: .value("Date", dot.date), y: .value("Left", dot.balance.amount.plotted), series: .value("Line", dot.line))
          .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
          .foregroundStyle(Palette.data.color)
      }
      ForEach(coming) { dot in
        LineMark(x: .value("Date", dot.date), y: .value("Left", dot.balance.amount.plotted), series: .value("Line", dot.line))
          .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 6]))
          .foregroundStyle(Palette.quietData.color)
      }
      ForEach(faster) { dot in
        LineMark(x: .value("Date", dot.date), y: .value("Left", dot.balance.amount.plotted), series: .value("Line", dot.line))
          .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
          .foregroundStyle(Palette.good.color)
      }
      if let picked {
        RuleMark(x: .value("Date", picked.date))
          .lineStyle(StrokeStyle(lineWidth: 1))
          .foregroundStyle(Palette.textSecondary.color)
          .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
            Callout(value: String(localized: "\(model.format.wholeMoney(picked.balance)) left"), detail: model.format.month(picked.on))
          }
      }
      if let marked = picked ?? past.last {
        PointMark(x: .value("Date", marked.date), y: .value("Left", marked.balance.amount.plotted)).symbolSize(90).foregroundStyle(Palette.data.color)
      }
    }
    .chartYScale(domain: 0...(report.loan.principal.amount.plotted * 1.08))
    .chartYAxis { quietAxis(short) }
    .chartXAxis {
      AxisMarks(values: .automatic(desiredCount: 4)) { value in
        if let date = value.as(Date.self) {
          AxisValueLabel { Text(date, format: .dateTime.month(.abbreviated).year(.twoDigits).locale(model.context.locale)).foregroundStyle(Palette.textSecondary.color) }
        }
      }
    }
    .chartXSelection(value: $selected)
    .hapticWhileScrubbing(picked?.id)
    .animation(Motion.move.animation(reduceMotion: reduceMotion), value: plan?.entry.amount)
    .frame(height: 190)
    .plotText()
    .accessibilityLabel("What is left of the loan over time")
  }

  /// "8L" or "800K", because full amounts would take half of the chart.
  private func short(_ value: Double) -> String {
    Decimal(value).formatted(.number.notation(.compactName).precision(.fractionLength(0...1)).locale(model.context.locale))
  }

  private func nearest(_ dots: [Dot]) -> Dot? {
    selected.flatMap { date in dots.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) } }
  }
}
