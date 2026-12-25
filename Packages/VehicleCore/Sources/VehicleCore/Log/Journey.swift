import Foundation

/// The log of one vehicle as a line from refill to refill, newest first, with everything else on the way.
///
/// Mileage and cost come from `MileageReport`. A figure that cannot be trusted is left out, and `Leg.gap` says why.
public struct Journey: Sendable {
  public struct Row: Identifiable, Hashable, Sendable {
    public enum Content: Hashable, Sendable {
      case refill(EnergyEntry)
      /// The way to the refill above it, from the one before.
      case leg(Leg)
      /// An expense or an odometer reading.
      case event(LogItem)
      /// Where the owner began to keep track.
      case start(Distance, Moment)
    }

    public enum ID: Hashable, Sendable {
      case item(UUID)
      case leg(to: UUID)
      case start
    }

    public let id: ID
    public let content: Content
    /// The line to the row above and below. `nil` at the ends.
    public fileprivate(set) var above: Line?
    public fileprivate(set) var below: Line?
  }

  /// Broken where something is missing: a fill-up, a sound odometer reading, or a refill the filter hides.
  public enum Line: Hashable, Sendable { case whole, broken }

  /// From one refill to the next, whichever kind they are.
  public struct Leg: Hashable, Sendable {
    public let startedAt: Moment
    public let endedAt: Moment
    /// `nil` when the odometer readings do not give one.
    public let kilometers: Decimal?
    public let days: Int
    /// The figures of the tank that the refill at the end finished.
    public let tank: Tank?
    /// Why there is no tank.
    public let gap: Gap?

    var line: Line { [.missedFill, .odometer].contains(gap) ? .broken : .whole }
  }

  public enum Gap: Hashable, Sendable {
    /// Its fuel is counted with the next full tank.
    case partialFill
    case missedFill
    /// A reading here is below an earlier one.
    case odometer
    case sameReading
    /// Mileage is measured from this full tank on.
    case noFullTankBefore
    case twoFuels
  }

  /// What was measured between two full tanks.
  public struct Tank: Hashable, Sendable {
    public let economy: Economy
    /// `nil` when any of it was paid in another currency, or nothing was paid.
    public let cost: DistanceCost?
    /// How many refills it took. More than one when partial fills came before, so the tank is longer than its leg.
    public let refills: Int
    /// Only when the change is large enough to mean something.
    public let comparison: Comparison?
  }

  public struct Comparison: Hashable, Sendable {
    /// 0.06 means 6% further on the same fuel. Positive is better in every unit.
    public let change: Decimal
    /// How many tanks before this one it is compared with.
    public let tanks: Int
  }

  /// One tank differs from the next by a few percent because of traffic and how full "full" is.
  private static let noise: Decimal = .exact("0.05")
  /// Recent enough to be the same season and the same habits.
  private static let baseline = 5

  /// Newest first.
  public let rows: [Row]

  /// - Parameter filter: Hides rows. The figures of the others always come from the whole history.
  public init(_ analysis: VehicleAnalysis, filter: LogFilter = LogFilter()) {
    let legs = Self.legs(analysis)
    let entries = analysis.entries
    let previous = Dictionary(uniqueKeysWithValues: zip(entries.dropFirst().map(\.id), entries))
    let items = Self.ordered(analysis)

    var rows: [Row] = []
    /// The line below the last refill that was passed, and whether one was hidden since the last row.
    var (line, isHiding) = (Line.whole, false)
    func add(_ id: Row.ID, _ content: Row.Content) {
      let above: Line? = rows.isEmpty ? nil : isHiding ? .broken : line
      if let above { rows[rows.count - 1].below = above }
      rows.append(Row(id: id, content: content, above: above))
      isHiding = false
    }

    for item in items {
      let isShown = filter.matches(item)
      guard case .energy(let entry) = item else {
        if isShown { add(.item(item.id), .event(item)) }
        continue
      }
      if isShown { add(.item(entry.id), .refill(entry)) } else { isHiding = true }
      let leg = legs[entry.id]
      line = leg?.line ?? .whole
      if isShown, let leg, let start = previous[entry.id], filter.matches(.energy(start)) { add(.leg(to: entry.id), .leg(leg)) }
    }

    let vehicle = analysis.history.vehicle
    if !filter.isNarrowing, let oldest = items.last, oldest.moment.date >= vehicle.startedAt.date {
      add(.start, .start(vehicle.startingOdometer, vehicle.startedAt))
    }
    self.rows = rows
  }

  /// Newest first. Entries of the same moment follow the odometer, as they do in the mileage.
  private static func ordered(_ analysis: VehicleAnalysis) -> [LogItem] {
    let places = Dictionary(
      analysis.timeline.points.enumerated().map { ($1.recordID, $0) }, uniquingKeysWith: { first, _ in first })
    return analysis.history.logItems
      .map { (item: $0, key: ($0.moment.date, places[$0.id] ?? -1, $0.id.uuidString)) }
      .sorted { $0.key > $1.key }
      .map(\.item)
  }

  /// Each leg by the refill at its end.
  private static func legs(_ analysis: VehicleAnalysis) -> [UUID: Leg] {
    let (entries, timeline) = (analysis.entries, analysis.timeline)
    // Nobody can tell which reading of a pair is the wrong one, so both are in doubt.
    let doubtful = Set(timeline.conflicts.flatMap { [$0.earlier.recordID, $0.later.recordID] })
    let tanks = tanks(analysis, doubtful: doubtful)
    let segments = Dictionary(analysis.mileage.segments.map { ($0.endEntryID, $0) }, uniquingKeysWith: { $1 })

    var legs: [UUID: Leg] = [:]
    for (start, end) in zip(entries, entries.dropFirst()) {
      let isDoubtful = doubtful.contains(start.id) || doubtful.contains(end.id)
      let distance = (timeline.kilometers(of: end.id) ?? 0) - (timeline.kilometers(of: start.id) ?? 0)
      let tank = tanks[end.id]
      let gap: Gap? =
        if isDoubtful || distance < 0 {
          .odometer
        } else if end.missedPrevious {
          .missedFill
        } else if analysis.mileage.availability == .notSeparable {
          .twoFuels
        } else if tank != nil {
          nil
        } else if distance == 0 {
          .sameReading
        } else if !end.isFull {
          .partialFill
        } else if let segment = segments[end.id] {
          segment.status == .invalid(.missedFill) ? .missedFill : .odometer
        } else {
          .noFullTankBefore
        }
      legs[end.id] = Leg(
        startedAt: start.moment, endedAt: end.moment, kilometers: isDoubtful || distance <= 0 ? nil : distance,
        days: max(0, end.moment.localDate.days(since: start.moment.localDate)), tank: gap == nil ? tank : nil, gap: gap)
    }
    return legs
  }

  /// Every tank with a figure that can be trusted, by the refill that finished it.
  private static func tanks(_ analysis: VehicleAnalysis, doubtful: Set<UUID>) -> [UUID: Tank] {
    let places = Dictionary(uniqueKeysWithValues: analysis.entries.enumerated().map { ($1.id, $0) })
    var tanks: [UUID: Tank] = [:]
    var earlier: [Economy] = []
    for segment in analysis.mileage.segments {
      guard let economy = segment.economy, !doubtful.contains(segment.startEntryID), !doubtful.contains(segment.endEntryID) else { continue }
      tanks[segment.endEntryID] = Tank(
        economy: economy, cost: segment.fuelCost(in: analysis.history.vehicle.currency),
        refills: (places[segment.endEntryID] ?? 0) - (places[segment.startEntryID] ?? 0),
        comparison: compare(economy, with: earlier.suffix(baseline)))
      earlier.append(economy)
    }
    return tanks
  }

  private static func compare(_ economy: Economy, with earlier: ArraySlice<Economy>) -> Comparison? {
    guard !earlier.isEmpty else { return nil }
    let usual = Economy(
      kilometers: earlier.reduce(0) { $0 + $1.kilometers }, quantity: earlier.reduce(0) { $0 + $1.quantity }, dimension: economy.dimension)
    let change = economy.improvement(over: usual)
    return abs(change) < noise ? nil : Comparison(change: change, tanks: earlier.count)
  }
}

extension MileageSegment {
  /// `nil` without a figure, when nothing was paid, or when any fill was paid in another currency.
  fileprivate func fuelCost(in currency: Currency) -> DistanceCost? {
    guard isValid, cost.excluding(currency).isEmpty, cost[currency].minorUnits > 0 else { return nil }
    return DistanceCost(cost, in: currency, kilometers: kilometers)
  }
}
