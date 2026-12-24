import Foundation

/// Every odometer reading of one vehicle in order, joined across odometer replacements.
public struct OdometerTimeline: Sendable {
  public enum Source: String, Sendable { case start, energy, expense, manual, replacement }

  public struct Point: Hashable, Sendable {
    public let recordID: UUID
    public let source: Source
    public let moment: Moment
    /// What the dashboard showed.
    public let reading: Distance
    /// Distance the vehicle has really covered. Equals the reading until an odometer is replaced.
    public let kilometers: Decimal
    /// Add this to later readings to get `kilometers`.
    let offset: Decimal
  }

  /// Two readings in the wrong order.
  public struct Conflict: Hashable, Sendable {
    public let earlier: Point
    public let later: Point
  }

  /// A new reading that does not fit next to an existing one.
  public struct Problem: Hashable, Sendable {
    public let neighbor: Point
    /// `true` when it is below an earlier reading, `false` when it is above a later one.
    public let isLowerThanEarlier: Bool
  }

  public let points: [Point]
  public let conflicts: [Conflict]
  private let kilometersByRecord: [UUID: Decimal]

  init(_ history: VehicleHistory) {
    var raw = [Raw(id: history.vehicle.id, source: .start, moment: history.vehicle.startedAt, reading: history.vehicle.startingOdometer)]
    raw.reserveCapacity(1 + history.readings.count + history.energyEntries.count + history.expenses.count)
    for entry in history.energyEntries where !entry.isDeleted {
      raw.append(Raw(id: entry.id, source: .energy, moment: entry.moment, reading: entry.odometer))
    }
    for expense in history.expenses where !expense.isDeleted {
      guard let odometer = expense.odometer else { continue }
      raw.append(Raw(id: expense.id, source: .expense, moment: expense.moment, reading: odometer))
    }
    for reading in history.readings where !reading.isDeleted {
      switch reading.kind {
      case .manual(let value):
        raw.append(Raw(id: reading.id, source: .manual, moment: reading.moment, reading: value))
      case .replacement(let oldFinal, let newStart):
        raw.append(
          Raw(id: reading.id, source: .replacement, moment: reading.moment, reading: newStart, oldFinal: oldFinal))
      }
    }
    raw.sort()

    var points: [Point] = []
    points.reserveCapacity(raw.count)
    var conflicts: [Conflict] = []
    var offset: Decimal = 0
    for item in raw {
      let kilometers = (item.oldFinal ?? item.reading).kilometers + offset
      if item.oldFinal != nil { offset = kilometers - item.reading.kilometers }
      let point = Point(
        recordID: item.id, source: item.source, moment: item.moment, reading: item.reading, kilometers: kilometers,
        offset: offset)
      if let previous = points.last, kilometers < previous.kilometers {
        conflicts.append(Conflict(earlier: previous, later: point))
      }
      points.append(point)
    }
    self.points = points
    self.conflicts = conflicts
    self.kilometersByRecord = Dictionary(points.map { ($0.recordID, $0.kilometers) }, uniquingKeysWith: { $1 })
  }

  private struct Raw: Comparable {
    let id: UUID
    let source: Source
    let moment: Moment
    let reading: Distance
    var oldFinal: Distance?

    /// By time. At the same time: the start first, then by reading, and a replacement last.
    static func < (a: Raw, b: Raw) -> Bool {
      if a.moment.date != b.moment.date { return a.moment.date < b.moment.date }
      if a.rank != b.rank { return a.rank < b.rank }
      let (x, y) = (a.reading.kilometers, b.reading.kilometers)
      return x != y ? x < y : a.id.uuidString < b.id.uuidString
    }

    private var rank: Int {
      switch source {
      case .start: 0
      case .replacement: 2
      default: 1
      }
    }
  }

  func kilometers(of recordID: UUID) -> Decimal? { kilometersByRecord[recordID] }

  /// Distance covered at a point in time, estimated in a straight line between readings.
  /// Never goes before the first reading or past the last one.
  func kilometers(at date: Date) -> Decimal? {
    guard let first = points.first, let last = points.last else { return nil }
    if date <= first.moment.date { return first.kilometers }
    if date >= last.moment.date { return last.kilometers }
    let next = firstIndex(after: date)
    let (before, after) = (points[next - 1], points[next])
    let span = after.moment.date.timeIntervalSince(before.moment.date)
    let share = Decimal(date.timeIntervalSince(before.moment.date)) / Decimal(span)
    return before.kilometers + (after.kilometers - before.kilometers) * share
  }

  func kilometers(in interval: DateInterval) -> Decimal? {
    guard let start = kilometers(at: interval.start), let end = kilometers(at: interval.end) else { return nil }
    return end - start
  }

  /// The last reading before a moment, to compare a new one with.
  public func reading(before moment: Moment, ignoring recordID: UUID? = nil) -> Point? {
    points.last { $0.moment.date < moment.date && $0.recordID != recordID }
  }

  /// Turns a dashboard reading on a given day into distance covered.
  func kilometers(for reading: Distance, on date: CalendarDate) -> Decimal {
    reading.kilometers + (points.last { $0.moment.localDate <= date }?.offset ?? 0)
  }

  /// Turns distance covered into what the current dashboard would show.
  func currentReading(forKilometers kilometers: Decimal, in unit: DistanceUnit) -> Distance {
    Distance(unit.from(kilometers: kilometers - (points.last?.offset ?? 0)), unit)
  }

  /// Checks a reading before it is saved. Pass the record's ID when editing an existing one.
  public func check(_ reading: Distance, at moment: Moment, replacing recordID: UUID? = nil) -> Problem? {
    let others = points.filter { $0.recordID != recordID }
    let offset = others.last { $0.moment.date <= moment.date }?.offset ?? 0
    let kilometers = reading.kilometers + offset
    if let earlier = others.last(where: { $0.moment.date < moment.date }), kilometers < earlier.kilometers {
      return Problem(neighbor: earlier, isLowerThanEarlier: true)
    }
    if let later = others.first(where: { $0.moment.date > moment.date }), kilometers > later.kilometers {
      return Problem(neighbor: later, isLowerThanEarlier: false)
    }
    return nil
  }

  private func firstIndex(after date: Date) -> Int {
    var (low, high) = (0, points.count)
    while low < high {
      let middle = (low + high) / 2
      if points[middle].moment.date <= date { low = middle + 1 } else { high = middle }
    }
    return low
  }
}

public struct DailyDistance: Hashable, Sendable {
  public enum Basis: Sendable { case measured, expected }

  public let kilometersPerDay: Decimal
  public let basis: Basis
}
