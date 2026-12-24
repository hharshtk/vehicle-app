import Foundation
import VehicleCore

/// Spending step by step through a period: days for one month, months for anything longer.
///
/// The totals are the ones the Log shows above each month, in the vehicle's own currency.
struct SpendTimeline: Sendable {
  struct Step: Identifiable, Hashable, Sendable {
    let start: CalendarDate
    let amount: Money
    var id: CalendarDate { start }
  }

  let isDaily: Bool
  let steps: [Step]

  init(_ history: VehicleHistory, period: StatsPeriod, today: CalendarDate) {
    let currency = history.vehicle.currency
    let months = LogMonth.list([history])
    let current = today.startOfMonth
    isDaily = period == .month
    if isDaily {
      let days = Dictionary(grouping: months.first { $0.start == current }?.items ?? []) { $0.moment.localDate }
      steps = (0...today.days(since: current)).map {
        let day = current.adding(days: $0)
        return Step(start: day, amount: CurrencyTotals((days[day] ?? []).compactMap(\.amount))[currency])
      }
    } else {
      let totals = Dictionary(uniqueKeysWithValues: months.map { ($0.start, $0.totals[currency]) })
      let first = months.last?.start ?? current
      var start =
        switch period {
        case .month, .all: first
        case .quarter: max(first, current.adding(months: -2))
        case .year: max(first, current.adding(months: -11))
        }
      var steps: [Step] = []
      while start <= current {
        steps.append(Step(start: start, amount: totals[start] ?? Money(minorUnits: 0, currency: currency)))
        start = start.adding(months: 1)
      }
      self.steps = steps
    }
  }

  /// Days or months with any spending. One alone has nothing to be compared with.
  var spentCount: Int { steps.count { $0.amount.minorUnits > 0 } }

  /// The step with the most spending, and the newest of them when two are the same.
  var highest: Step? {
    steps.max { ($0.amount.minorUnits, $0.start) < ($1.amount.minorUnits, $1.start) }.flatMap { $0.amount.minorUnits > 0 ? $0 : nil }
  }
}
