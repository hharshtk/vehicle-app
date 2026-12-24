import Foundation

/// When a planned service is due, by date or by distance, whichever comes first.
public struct ServiceForecast: Hashable, Sendable {
  public enum Trigger: Sendable { case date, distance }

  public let lastDoneOn: CalendarDate
  public let dueByTime: CalendarDate?
  /// Distance covered when it falls due. See `dueReading` for what the dashboard will show.
  public let dueKilometers: Decimal?
  public let dueReading: Distance?
  public let dailyDistance: DailyDistance?
  public let estimatedKilometersToday: Decimal
  /// From today's estimate. Negative when it has passed.
  public let remainingKilometers: Decimal?
  /// The earlier of the two. `nil` when it is due by distance and the daily distance is unknown.
  public let dueDate: CalendarDate?
  public let trigger: Trigger?
  /// The date is a prediction and must be labelled "estimated".
  public let isEstimated: Bool
  public let isOverdue: Bool
  /// How much of the interval is used up, by time or distance, whichever is further. 1 means due.
  public let progress: Double
}

extension VehicleAnalysis {
  /// Rule 9: readings from the past 90 days that are at least 14 days apart, otherwise the owner's own estimate.
  public func dailyDistance(today: CalendarDate) -> DailyDistance? {
    let window = today.adding(days: -90)...today
    let recent = timeline.points.filter { window.contains($0.moment.localDate) }
    if let first = recent.first, let last = recent.last {
      let days = last.moment.localDate.days(since: first.moment.localDate)
      let kilometers = last.kilometers - first.kilometers
      if days >= 14, kilometers >= 0 {
        return DailyDistance(kilometersPerDay: kilometers / Decimal(days), basis: .measured)
      }
    }
    return history.vehicle.expectedMonthlyDistance.map {
      DailyDistance(kilometersPerDay: $0.kilometers / .exact("30.4"), basis: .expected)
    }
  }

  /// Rule 10.
  public func forecast(for plan: ServicePlan, today: CalendarDate) -> ServiceForecast {
    let last = lastDone(plan)
    let rate = dailyDistance(today: today)
    let reading = timeline.points.last
    let covered = reading?.kilometers ?? last.kilometers
    let readOn = reading?.moment.localDate ?? today
    let estimated = covered + (rate?.kilometersPerDay ?? 0) * Decimal(max(0, today.days(since: readOn)))

    let dueByTime = plan.everyMonths.map { last.on.adding(months: $0) }
    let dueKilometers = plan.everyDistance.map { last.kilometers + $0.kilometers }

    var byDistance: (date: CalendarDate, isEstimated: Bool)?
    if let dueKilometers {
      if let crossed = timeline.points.first(where: { $0.moment.localDate >= last.on && $0.kilometers >= dueKilometers }) {
        byDistance = (crossed.moment.localDate, false)
      } else if let rate, rate.kilometersPerDay > 0 {
        // Rounded first, so 29.999… days does not become 29.
        let days = ((dueKilometers - covered) / rate.kilometersPerDay).rounded(6).rounded(0, .down)
        byDistance = (readOn.adding(days: days.integer), true)
      }
    }

    let distanceIsFirst =
      switch (byDistance, dueByTime) {
      case (let distance?, let time?): distance.date < time
      case (.some, nil): true
      default: false
      }
    let dueDate = distanceIsFirst ? byDistance?.date : dueByTime
    let passedDistance = byDistance.map { !$0.isEstimated } ?? false

    return ServiceForecast(
      lastDoneOn: last.on, dueByTime: dueByTime, dueKilometers: dueKilometers,
      dueReading: dueKilometers.map { timeline.currentReading(forKilometers: $0, in: history.vehicle.distanceUnit) },
      dailyDistance: rate, estimatedKilometersToday: estimated,
      remainingKilometers: dueKilometers.map { $0 - estimated }, dueDate: dueDate,
      trigger: dueDate == nil ? nil : (distanceIsFirst ? .distance : .date),
      isEstimated: distanceIsFirst && !passedDistance,
      isOverdue: passedDistance || (dueDate.map { $0 < today } ?? false),
      progress: max(
        dueByTime.map { Self.share(today.days(since: last.on), of: $0.days(since: last.on)) } ?? 0,
        dueKilometers.map { Self.share(estimated - last.kilometers, of: $0 - last.kilometers) } ?? 0))
  }

  private static func share(_ part: Int, of whole: Int) -> Double { share(Decimal(part), of: Decimal(whole)) }

  private static func share(_ part: Decimal, of whole: Decimal) -> Double {
    guard whole > 0 else { return 1 }
    return max(0, NSDecimalNumber(decimal: part / whole).doubleValue)
  }

  /// The newest service that completed this plan, or the starting point the owner gave.
  private func lastDone(_ plan: ServicePlan) -> (on: CalendarDate, kilometers: Decimal) {
    let done = Set(history.serviceItems.filter { $0.planID == plan.id && !$0.isDeleted }.map(\.expenseID))
    let newest = history.expenses.filter { done.contains($0.id) && !$0.isDeleted }.max { $0.moment.date < $1.moment.date }
    if let newest, newest.moment.localDate >= plan.startedOn {
      let kilometers = timeline.kilometers(of: newest.id) ?? timeline.kilometers(at: newest.moment.date)
      return (newest.moment.localDate, kilometers ?? 0)
    }
    return (plan.startedOn, timeline.kilometers(for: plan.startedAt, on: plan.startedOn))
  }
}
