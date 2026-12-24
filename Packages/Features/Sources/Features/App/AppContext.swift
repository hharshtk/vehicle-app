import Foundation
import VehicleCore

/// The clock and region of this phone. Tests replace them.
public struct AppContext: Sendable {
  public var now: @Sendable () -> Date
  public var timeZone: @Sendable () -> TimeZone
  public var locale: Locale

  public init(
    now: @escaping @Sendable () -> Date = { Date() },
    timeZone: @escaping @Sendable () -> TimeZone = { .autoupdatingCurrent }, locale: Locale = .autoupdatingCurrent
  ) {
    self.now = now
    self.timeZone = timeZone
    self.locale = locale
  }

  var moment: Moment { moment(at: now()) }
  var today: CalendarDate { CalendarDate(now(), in: timeZone()) }
  var region: RegionDefaults { RegionDefaults(locale: locale) }

  func moment(at date: Date) -> Moment { Moment(date: date, timeZoneID: timeZone().identifier) }
}
