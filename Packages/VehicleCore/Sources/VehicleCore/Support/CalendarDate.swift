import Foundation

/// A day with no time and no time zone, for anything that is due "on the 31st".
///
/// Uses plain Gregorian arithmetic, so daylight saving and travel cannot move it.
public struct CalendarDate: Hashable, Comparable, Sendable, CustomStringConvertible {
  public let year: Int
  public let month: Int
  public let day: Int

  public init?(year: Int, month: Int, day: Int) {
    guard (1...12).contains(month), (1...Self.daysIn(month: month, year: year)).contains(day) else { return nil }
    self.init(uncheckedYear: year, month: month, day: day)
  }

  /// Reads `2027-02-28`.
  public init?(_ text: String) {
    let parts = text.split(separator: "-", omittingEmptySubsequences: false)
    guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
      let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
    else { return nil }
    self.init(year: year, month: month, day: day)
  }

  public init(_ date: Date, in timeZone: TimeZone) {
    let local = date.timeIntervalSince1970 + Double(timeZone.secondsFromGMT(for: date))
    self.init(dayNumber: Int((local / 86_400).rounded(.down)))
  }

  private init(uncheckedYear year: Int, month: Int, day: Int) {
    self.year = year
    self.month = month
    self.day = day
  }

  public var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

  /// The first moment of this day. Uses the calendar because some zones skip midnight.
  public func start(in timeZone: TimeZone) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let components = DateComponents(year: year, month: month, day: day)
    guard let date = calendar.date(from: components) else {
      preconditionFailure("No start for \(self)")
    }
    return calendar.startOfDay(for: date)
  }

  public static func < (a: Self, b: Self) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }

  public func days(since other: CalendarDate) -> Int { dayNumber - other.dayNumber }

  public func adding(days: Int) -> CalendarDate { CalendarDate(dayNumber: dayNumber + days) }

  /// Moves by whole months and clamps to the end of short months.
  public func adding(months: Int) -> CalendarDate {
    Self.clamped(monthIndex: monthIndex + months, day: day)
  }

  /// A day of the same month, or its last one when the month is shorter.
  public static func day(_ day: Int, inMonthOf date: CalendarDate) -> CalendarDate { clamped(monthIndex: date.monthIndex, day: day) }

  public var startOfMonth: CalendarDate { CalendarDate(uncheckedYear: year, month: month, day: 1) }

  /// The whole month this day is in. It ends when the next one starts.
  public func month(in timeZone: TimeZone) -> DateInterval {
    DateInterval(start: startOfMonth.start(in: timeZone), end: startOfMonth.adding(months: 1).start(in: timeZone))
  }

  /// Months since year 0, used to step through months without losing the anchor day.
  var monthIndex: Int { year * 12 + month - 1 }

  static func clamped(monthIndex: Int, day: Int) -> CalendarDate {
    let (year, month) = monthIndex.quotientAndRemainder(dividingBy: 12)
    let last = daysIn(month: month + 1, year: year)
    return CalendarDate(uncheckedYear: year, month: month + 1, day: min(max(day, 1), last))
  }

  static func daysIn(month: Int, year: Int) -> Int {
    switch month {
    case 2: (year.isMultiple(of: 4) && !year.isMultiple(of: 100)) || year.isMultiple(of: 400) ? 29 : 28
    case 4, 6, 9, 11: 30
    default: 31
    }
  }

  // Days since 1 January 1970. Years start in March, so the leap day comes last.
  private var dayNumber: Int {
    let y = month <= 2 ? year - 1 : year
    let era = Self.floorDivide(y, 400)
    let yearOfEra = y - era * 400
    let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
    let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
    return era * 146_097 + dayOfEra - 719_468
  }

  private init(dayNumber: Int) {
    let z = dayNumber + 719_468
    let era = Self.floorDivide(z, 146_097)
    let dayOfEra = z - era * 146_097
    let yearOfEra = (dayOfEra - dayOfEra / 1_460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
    let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
    let shifted = (5 * dayOfYear + 2) / 153
    let month = shifted < 10 ? shifted + 3 : shifted - 9
    self.init(
      uncheckedYear: yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month: month,
      day: dayOfYear - (153 * shifted + 2) / 5 + 1)
  }

  private static func floorDivide(_ a: Int, _ b: Int) -> Int { a >= 0 ? a / b : (a - b + 1) / b }
}

extension CalendarDate: Codable {
  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    let text = try container.decode(String.self)
    guard let date = CalendarDate(text) else {
      throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a date: \(text)")
    }
    self = date
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(description)
  }
}

/// An exact time, plus the zone it happened in, so an entry keeps its day when the owner travels.
public struct Moment: Hashable, Codable, Sendable {
  public var date: Date
  public var timeZoneID: String

  public init(date: Date, timeZoneID: String) {
    self.date = date
    self.timeZoneID = timeZoneID
  }

  public var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .gmt }
  public var localDate: CalendarDate { CalendarDate(date, in: timeZone) }
}
