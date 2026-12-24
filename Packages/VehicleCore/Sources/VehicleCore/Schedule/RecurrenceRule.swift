import Foundation

public enum PaymentFrequency: String, Codable, CaseIterable, Sendable {
  case weekly, monthly, quarterly, halfYearly, yearly

  /// `nil` for weekly, which counts days.
  var months: Int? {
    switch self {
    case .weekly: nil
    case .monthly: 1
    case .quarterly: 3
    case .halfYearly: 6
    case .yearly: 12
    }
  }
}

/// Repeats on an anchor day. Short months use their last day, and the next month returns to the anchor.
public struct RecurrenceRule: Hashable, Codable, Sendable {
  public var frequency: PaymentFrequency
  public var start: CalendarDate
  /// Day of the month. Kept apart from `start`, so starting in February does not lose the 31st.
  public var anchorDay: Int

  public init(frequency: PaymentFrequency, start: CalendarDate, anchorDay: Int) {
    self.frequency = frequency
    self.start = start
    self.anchorDay = anchorDay
  }

  public func nextDueDate(onOrAfter date: CalendarDate) -> CalendarDate {
    let earliest = max(date, start)
    var index = max(0, periods(before: earliest) - 1)
    while dueDate(at: index) < earliest { index += 1 }
    return dueDate(at: index)
  }

  public func dueDates(from first: CalendarDate, through last: CalendarDate) -> [CalendarDate] {
    var dates: [CalendarDate] = []
    var date = nextDueDate(onOrAfter: first)
    while date <= last {
      dates.append(date)
      date = nextDueDate(onOrAfter: date.adding(days: 1))
    }
    return dates
  }

  /// One period earlier, even when that is before the start.
  func dueDate(before date: CalendarDate) -> CalendarDate {
    guard let months = frequency.months else { return date.adding(days: -7) }
    return .clamped(monthIndex: date.monthIndex - months, day: anchorDay)
  }

  /// Names the period a due date belongs to. Moving the anchor day within a month keeps the name.
  public func period(of dueDate: CalendarDate) -> String {
    frequency == .weekly ? dueDate.description : String(dueDate.description.prefix(7))
  }

  private func dueDate(at index: Int) -> CalendarDate {
    guard let months = frequency.months else { return start.adding(days: 7 * index) }
    return .clamped(monthIndex: start.monthIndex + months * index, day: anchorDay)
  }

  private func periods(before date: CalendarDate) -> Int {
    guard let months = frequency.months else { return date.days(since: start) / 7 }
    return (date.monthIndex - start.monthIndex) / months
  }
}
