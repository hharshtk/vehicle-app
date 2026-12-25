import DesignSystem
import Foundation
import VehicleCore
import VehicleData

/// One vehicle with everything its screens show, worked out in advance.
struct VehicleSnapshot: Identifiable, Sendable {
  let analysis: VehicleAnalysis
  let paint: RGB
  /// Newest first.
  let log: [LogItem]
  let monthSpend: CurrencyTotals
  let documents: [VehicleDocument]
  /// Oldest first.
  let loans: [LoanReport]
  /// What needs the owner next. An instalment that the bank takes by itself does not.
  let nextDue: DueItem?
  /// 0 is clean, 1 is due for a wash.
  let dust: Double
  /// The figure of the tank that a fill finished.
  let economies: [UUID: Economy]

  var id: UUID { vehicle.id }
  var vehicle: Vehicle { analysis.history.vehicle }

  /// What the next entry is most likely about: the fuel of the newest one, at the kind of place that is asked for.
  func usualSource(for kind: StationKind? = nil) -> EnergySource {
    func fits(_ source: EnergySource) -> Bool { kind.map { StationKind(source) == $0 } ?? true }
    let newest = analysis.history.energyEntries.filter { !$0.isDeleted && fits($0.source) }.max { $0.moment.date < $1.moment.date }
    return newest?.source ?? vehicle.energySources.first(where: fits) ?? vehicle.primaryEnergy
  }

  /// Which prices at a pump or charger compare for this vehicle.
  func fuel(for kind: StationKind) -> StationVisits.Fuel {
    let source = usualSource(for: kind)
    return StationVisits.Fuel(source: source, unit: vehicle.quantityUnit(for: source), currency: vehicle.currency)
  }
}

/// Everything the app shows, calculated from what is stored.
struct GarageSnapshot: Sendable {
  var vehicles: [VehicleSnapshot] = []
  var archived: [VehicleSnapshot] = []
  var due: [DueItem] = []
  /// What was paid at each pump, whichever vehicle was there.
  var visits = StationVisits()

  @concurrent
  static func make(_ contents: GarageContents, today: CalendarDate, timeZone: TimeZone) async -> GarageSnapshot {
    let analyses = contents.histories.map(VehicleAnalysis.init)
    let active = analyses.filter { $0.history.vehicle.archivedAt == nil }
    let entries = Dictionary(grouping: contents.loanEntries, by: \.loanID)
    let loans = contents.loans.sorted { ($0.firstDue, $0.id.uuidString) < ($1.firstDue, $1.id.uuidString) }
      .map { LoanReport($0, entries: entries[$0.id] ?? [], today: today) }
    let due = DueItem.list(
      active, documents: contents.documents, payments: contents.payments, records: contents.paymentRecords, loans: loans, today: today)
    let month = today.month(in: timeZone)

    func snapshot(_ analysis: VehicleAnalysis) -> VehicleSnapshot {
      let vehicle = analysis.history.vehicle
      let paint = RGB(hex: vehicle.paintHex) ?? Paint.gray.rgb
      let washes = contents.payments.filter { $0.vehicleID == vehicle.id && $0.category == .cleaning && $0.isActive }
      return VehicleSnapshot(
        analysis: analysis, paint: paint, log: analysis.history.logItems, monthSpend: analysis.spend(in: month),
        documents: contents.documents.filter { $0.vehicleID == vehicle.id }, loans: loans.filter { $0.loan.vehicleID == vehicle.id },
        nextDue: due.first { ($0.vehicleID == vehicle.id || $0.vehicleID == nil) && !$0.happensByItself },
        dust: washes.map { $0.progress(contents.paymentRecords, today: today) }.max() ?? 0,
        economies: Dictionary(
          analysis.mileage.segments.compactMap { segment in segment.economy.map { (segment.endEntryID, $0) } },
          uniquingKeysWith: { $1 }))
    }
    return GarageSnapshot(
      vehicles: active.map(snapshot), archived: analyses.filter { $0.history.vehicle.archivedAt != nil }.map(snapshot),
      due: due, visits: StationVisits(contents.histories))
  }
}
