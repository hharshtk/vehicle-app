import Foundation

/// The distance and fuel between two full tanks.
public struct MileageSegment: Hashable, Sendable {
  public enum Reason: Hashable, Sendable { case missedFill, noDistance, odometerConflict }
  public enum Status: Hashable, Sendable {
    case valid
    case invalid(Reason)
  }

  public let startEntryID: UUID
  public let endEntryID: UUID
  public let startedAt: Moment
  public let endedAt: Moment
  public let kilometers: Decimal
  /// Litres, kilograms or kilowatt-hours used.
  public let quantity: Decimal
  public let status: Status
  let dimension: EnergyDimension
  let cost: CurrencyTotals

  public var isValid: Bool { status == .valid }

  public var economy: Economy? {
    isValid ? Economy(kilometers: kilometers, quantity: quantity, dimension: dimension) : nil
  }
}

public struct MileageReport: Sendable {
  public enum Availability: Hashable, Sendable {
    case ready
    /// How many more full tanks are needed for a first figure.
    case needsFullFills(Int)
    /// Two energy sources share one odometer, so mileage cannot be split between them.
    case notSeparable
  }

  public let availability: Availability
  public let segments: [MileageSegment]
  /// Total distance ÷ total fuel. Never the mean of the individual figures.
  public let average: Economy?
  public let best: MileageSegment?
  public let worst: MileageSegment?
  public let fuelCost: DistanceCost?

  /// The newest tank with a figure.
  public var latest: MileageSegment? { segments.last(where: \.isValid) }

  init(entries: [EnergyEntry], vehicle: Vehicle, timeline: OdometerTimeline) {
    if vehicle.secondaryEnergy != nil || Set(entries.map(\.source)).count > 1 {
      availability = .notSeparable
      segments = []
      (average, best, worst, fuelCost) = (nil, nil, nil, nil)
      return
    }

    var builder = SegmentBuilder(timeline: timeline)
    for entry in entries { builder.add(entry) }
    segments = builder.segments

    let valid = segments.filter(\.isValid)
    guard let first = valid.first else {
      availability = .needsFullFills(builder.hasOpenSegment ? 1 : 2)
      (average, best, worst, fuelCost) = (nil, nil, nil, nil)
      return
    }
    availability = .ready
    average = Economy(
      kilometers: valid.reduce(0) { $0 + $1.kilometers }, quantity: valid.reduce(0) { $0 + $1.quantity },
      dimension: first.dimension)

    (best, worst) = (valid.best, valid.worst)
    fuelCost = Self.fuelCost(of: valid, in: vehicle.currency)
  }

  /// A tank with any foreign fill is left out whole, so its distance does not dilute the cost.
  private static func fuelCost(of segments: [MileageSegment], in currency: Currency) -> DistanceCost? {
    var kilometers: Decimal = 0
    var paid = CurrencyTotals()
    var foreign = CurrencyTotals()
    for segment in segments {
      let others = segment.cost.excluding(currency)
      if others.isEmpty {
        kilometers += segment.kilometers
        paid.add(segment.cost[currency])
      } else {
        for money in others { foreign.add(money) }
      }
    }
    return DistanceCost(total: paid[currency], kilometers: kilometers, excluded: foreign.all)
  }
}

extension [MileageSegment] {
  /// Tanks without a figure do not count. On a tie the earlier one wins.
  var best: MileageSegment? { pick { $0.isBetter(than: $1) } }
  var worst: MileageSegment? { pick { $1.isBetter(than: $0) } }

  private func pick(_ wins: (Economy, Economy) -> Bool) -> MileageSegment? {
    var winner: (segment: MileageSegment, economy: Economy)?
    for segment in self {
      guard let economy = segment.economy else { continue }
      if winner.map({ wins(economy, $0.economy) }) ?? true { winner = (segment, economy) }
    }
    return winner?.segment
  }
}

/// Walks through fills in order and closes a segment at each full one.
private struct SegmentBuilder {
  let timeline: OdometerTimeline
  private(set) var segments: [MileageSegment] = []
  private var start: EnergyEntry?
  private var quantity: Decimal = 0
  private var cost = CurrencyTotals()
  private var missedFill = false

  init(timeline: OdometerTimeline) { self.timeline = timeline }

  var hasOpenSegment: Bool { start != nil }

  mutating func add(_ entry: EnergyEntry) {
    guard let start else {
      if entry.isFull { open(at: entry) }
      return
    }
    quantity += entry.quantity.canonical
    cost.add(entry.total)
    missedFill = missedFill || entry.missedPrevious
    if entry.isFull {
      close(from: start, to: entry)
      open(at: entry)
    }
  }

  private mutating func open(at entry: EnergyEntry) {
    start = entry
    quantity = 0
    cost = CurrencyTotals()
    missedFill = false
  }

  private mutating func close(from start: EnergyEntry, to end: EnergyEntry) {
    let kilometers = (timeline.kilometers(of: end.id) ?? 0) - (timeline.kilometers(of: start.id) ?? 0)
    let status: MileageSegment.Status =
      if missedFill {
        .invalid(.missedFill)
      } else if kilometers < 0 {
        .invalid(.odometerConflict)
      } else if kilometers == 0 || quantity <= 0 {
        .invalid(.noDistance)
      } else {
        .valid
      }
    segments.append(
      MileageSegment(
        startEntryID: start.id, endEntryID: end.id, startedAt: start.moment, endedAt: end.moment,
        kilometers: kilometers, quantity: quantity, status: status, dimension: end.source.dimension, cost: cost))
  }
}
