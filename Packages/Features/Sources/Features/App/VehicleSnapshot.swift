import DesignSystem
import Foundation
import VehicleCore
import VehicleData

/// One vehicle with everything its screens show, worked out in advance.
struct VehicleSnapshot: Identifiable, Sendable {
  let analysis: VehicleAnalysis
  let paint: RGB
  let accent: ThemeColor
  let stage: StageColors
  /// Newest first.
  let log: [LogItem]
  let monthSpend: CurrencyTotals
  let documents: [VehicleDocument]
  let nextDue: DueItem?
  /// 0 is clean, 1 is due for a wash.
  let dust: Double
  /// The figure of the tank that a fill finished.
  let economies: [UUID: Economy]

  var id: UUID { vehicle.id }
  var vehicle: Vehicle { analysis.history.vehicle }
}

/// Everything the app shows, calculated from what is stored.
struct GarageSnapshot: Sendable {
  var vehicles: [VehicleSnapshot] = []
  var archived: [VehicleSnapshot] = []
  var due: [DueItem] = []

  @concurrent
  static func make(_ contents: GarageContents, today: CalendarDate, timeZone: TimeZone) async -> GarageSnapshot {
    let analyses = contents.histories.map(VehicleAnalysis.init)
    let active = analyses.filter { $0.history.vehicle.archivedAt == nil }
    let due = DueItem.list(
      active, documents: contents.documents, payments: contents.payments, records: contents.paymentRecords, today: today)
    let month = today.month(in: timeZone)

    func snapshot(_ analysis: VehicleAnalysis) -> VehicleSnapshot {
      let vehicle = analysis.history.vehicle
      let paint = RGB(hex: vehicle.paintHex) ?? Paint.gray.rgb
      let washes = contents.payments.filter { $0.vehicleID == vehicle.id && $0.category == .cleaning && $0.isActive }
      return VehicleSnapshot(
        analysis: analysis, paint: paint, accent: Accent.color(forPaint: paint), stage: StageColors(paint: paint),
        log: analysis.history.logItems, monthSpend: analysis.spend(in: month),
        documents: contents.documents.filter { $0.vehicleID == vehicle.id },
        nextDue: due.first { $0.vehicleID == vehicle.id || $0.vehicleID == nil },
        dust: washes.map { $0.progress(contents.paymentRecords, today: today) }.max() ?? 0,
        economies: Dictionary(
          analysis.mileage.segments.compactMap { segment in segment.economy.map { (segment.endEntryID, $0) } },
          uniquingKeysWith: { $1 }))
    }
    return GarageSnapshot(
      vehicles: active.map(snapshot), archived: analyses.filter { $0.history.vehicle.archivedAt != nil }.map(snapshot),
      due: due)
  }
}
