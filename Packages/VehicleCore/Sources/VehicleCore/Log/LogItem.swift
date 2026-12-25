import Foundation

/// What an entry is about, for filters, colours and totals.
public enum EntryKind: Hashable, Sendable {
  case energy
  case expense(ExpenseCategory)
  case reading
}

/// Anything the owner has logged.
public enum LogItem: Identifiable, Hashable, Sendable {
  case energy(EnergyEntry)
  case expense(Expense, [ServiceRecordItem])
  case reading(OdometerReading)

  public var id: UUID {
    switch self {
    case .energy(let entry): entry.id
    case .expense(let expense, _): expense.id
    case .reading(let reading): reading.id
    }
  }

  public var vehicleID: UUID {
    switch self {
    case .energy(let entry): entry.vehicleID
    case .expense(let expense, _): expense.vehicleID
    case .reading(let reading): reading.vehicleID
    }
  }

  public var moment: Moment {
    switch self {
    case .energy(let entry): entry.moment
    case .expense(let expense, _): expense.moment
    case .reading(let reading): reading.moment
    }
  }

  public var kind: EntryKind {
    switch self {
    case .energy: .energy
    case .expense(let expense, _): .expense(expense.category)
    case .reading: .reading
    }
  }

  public var amount: Money? {
    switch self {
    case .energy(let entry): entry.total
    case .expense(let expense, _): expense.amount
    case .reading: nil
    }
  }

  /// The records behind this entry, to delete or restore together.
  public var records: [any VehicleRecord] {
    switch self {
    case .energy(let entry): [entry]
    case .expense(let expense, let items): [expense] + items
    case .reading(let reading): [reading]
    }
  }

  fileprivate var searchable: [String] {
    switch self {
    case .energy(let entry): [entry.station, entry.note]
    case .expense(let expense, let items): [expense.title, expense.vendor, expense.note] + items.map(\.customName)
    case .reading: []
    }
  }
}

extension VehicleHistory {
  /// Every entry of this vehicle, newest first.
  public var logItems: [LogItem] {
    let services = Dictionary(grouping: serviceItems.filter { !$0.isDeleted }, by: \.expenseID)
    var items = energyEntries.filter { !$0.isDeleted }.map(LogItem.energy)
    items += expenses.filter { !$0.isDeleted }.map { LogItem.expense($0, services[$0.id] ?? []) }
    items += readings.filter { !$0.isDeleted }.map(LogItem.reading)
    return items.sorted { ($0.moment.date, $0.id.uuidString) > ($1.moment.date, $1.id.uuidString) }
  }
}

public struct LogFilter: Hashable, Sendable {
  /// Empty means every vehicle.
  public var vehicleIDs: Set<UUID>
  /// Empty means every kind.
  public var kinds: Set<EntryKind>
  public var search: String

  public init(vehicleIDs: Set<UUID> = [], kinds: Set<EntryKind> = [], search: String = "") {
    self.vehicleIDs = vehicleIDs
    self.kinds = kinds
    self.search = search
  }

  /// Whether it hides anything within one vehicle.
  var isNarrowing: Bool { !kinds.isEmpty || !search.trimmingCharacters(in: .whitespaces).isEmpty }

  public func matches(_ item: LogItem) -> Bool {
    guard vehicleIDs.isEmpty || vehicleIDs.contains(item.vehicleID), kinds.isEmpty || kinds.contains(item.kind) else {
      return false
    }
    let text = search.trimmingCharacters(in: .whitespaces)
    return text.isEmpty || item.searchable.contains { $0.localizedStandardContains(text) }
  }
}

/// One month of the log with its total.
public struct LogMonth: Identifiable, Hashable, Sendable {
  /// The first day of the month.
  public let start: CalendarDate
  public let items: [LogItem]
  public let totals: CurrencyTotals

  public var id: CalendarDate { start }

  /// Newest first. An entry belongs to the month of the place where it was made.
  public static func list(_ histories: [VehicleHistory], filter: LogFilter = LogFilter()) -> [LogMonth] {
    let items = histories.flatMap(\.logItems).filter(filter.matches)
    return Dictionary(grouping: items) { $0.moment.localDate.startOfMonth }
      .map { start, items in
        LogMonth(
          start: start, items: items.sorted { ($0.moment.date, $0.id.uuidString) > ($1.moment.date, $1.id.uuidString) },
          totals: CurrencyTotals(items.compactMap(\.amount)))
      }
      .sorted { $0.start > $1.start }
  }
}
