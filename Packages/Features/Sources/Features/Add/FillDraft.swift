import Foundation
import Observation
import VehicleCore

/// A fill-up or charge while it is typed.
@MainActor @Observable
final class FillDraft {
  let vehicle: VehicleSnapshot
  let odometer: OdometerInput
  let photo: PhotoInput
  private(set) var quantity = ""
  private(set) var price = ""
  private(set) var total = ""
  private(set) var calculated: FillCalculator.Field?
  var isFull: Bool
  var missedPrevious: Bool
  var date: Date { didSet { odometer.moment = moment } }
  /// The pump or charger, with its link to the map if it has one.
  private(set) var place: Station
  /// Other IDs of a place that was just picked from the map.
  private var alternateIDs: Set<String> = []
  private var choseStation: Bool
  var note: String
  private(set) var source: EnergySource
  private(set) var currency: Currency

  private let original: EnergyEntry?
  private let visits: StationVisits
  private let context: AppContext
  private let format: Format
  private var calculator: FillCalculator

  /// - Parameters:
  ///   - pick: A pump that was chosen before the form opened.
  ///   - visits: Every earlier fill-up at a place from the map.
  init(
    _ vehicle: VehicleSnapshot, editing entry: EnergyEntry? = nil, at pick: StationPick? = nil, photo: PhotoInput = PhotoInput(),
    visits: StationVisits = StationVisits(), context: AppContext, format: Format
  ) {
    self.vehicle = vehicle
    original = entry
    self.context = context
    self.format = format
    self.photo = photo
    self.visits = visits

    // The menu can change the vehicle after the pump was chosen, and a car without a plug has no use for a charger.
    let pick = pick.flatMap { pick in vehicle.vehicle.energySources.contains { StationKind($0) == pick.kind } ? pick : nil }
    let source = entry?.source ?? vehicle.usualSource(for: pick?.kind)
    self.source = source
    currency = entry?.total.currency ?? vehicle.vehicle.currency
    isFull = entry?.isFull ?? true
    missedPrevious = entry?.missedPrevious ?? false
    date = entry?.moment.date ?? context.now()
    place = entry?.place ?? pick?.station ?? vehicle.analysis.lastEntry(of: source)?.place ?? Station(name: "")
    alternateIDs = pick?.alternateIDs ?? []
    choseStation = entry != nil || pick != nil
    note = entry?.note ?? ""
    calculator = FillCalculator(currency: entry?.total.currency ?? vehicle.vehicle.currency)
    odometer = OdometerInput(
      vehicle, reading: entry?.odometer, moment: entry?.moment ?? context.moment, replacing: entry?.id, format: format)

    if let entry {
      // The calculated field goes first, so it is the one that gives way.
      let values: [FillCalculator.Field: Decimal] = [
        .quantity: entry.quantity.value, .unitPrice: entry.unitPrice, .total: entry.total.amount,
      ]
      let last = entry.calculatedField ?? .total
      for field in [last] + FillCalculator.Field.allCases.filter({ $0 != last }) { calculator.enter(values[field], for: field) }
      showValues()
    } else {
      prefillPrice()
    }
  }

  // MARK: Any two of three

  func type(_ text: String, for field: FillCalculator.Field) {
    guard text != self[field] else { return }
    calculator.enter(format.decimal(from: text), for: field)
    showValues()
    self[field] = text  // Exactly as typed, such as "32." on the way to "32.5".
  }

  private func showValues() {
    quantity = calculator.quantity.map { format.editable($0) } ?? ""
    price = calculator.unitPrice.map { format.editable($0, max(3, currency.minorDigits + 1)) } ?? ""
    total = calculator.total.map { format.editable($0, currency.minorDigits) } ?? ""
    calculated = calculator.calculated
  }

  subscript(field: FillCalculator.Field) -> String {
    get {
      switch field {
      case .quantity: quantity
      case .unitPrice: price
      case .total: total
      }
    }
    set {
      switch field {
      case .quantity: quantity = newValue
      case .unitPrice: price = newValue
      case .total: total = newValue
      }
    }
  }

  // MARK: Choices

  func choose(_ source: EnergySource) {
    guard source != self.source else { return }
    self.source = source
    // The last petrol pump is no guess for a charge.
    if !choseStation { place = vehicle.analysis.lastEntry(of: source)?.place ?? Station(name: "") }
    restart()
  }

  func choose(_ currency: Currency) {
    guard currency != self.currency else { return }
    self.currency = currency
    restart()
  }

  /// The old numbers belong to another fuel or currency.
  private func restart() {
    let amount = calculator.calculated == .quantity ? nil : calculator.quantity
    calculator = FillCalculator(currency: currency)
    prefillPrice()
    if let amount { calculator.enter(amount, for: .quantity) }
    showValues()
  }

  private func prefillPrice() {
    let last = vehicle.analysis.lastEntry(of: source)
    if let last, last.total.currency == currency, last.quantity.unit == unit, last.unitPrice > 0 {
      calculator = FillCalculator(currency: currency, lastPrice: last.unitPrice)
    }
    showValues()
  }

  // MARK: Station

  /// The name. Typing another one removes the link to the map.
  var station: String {
    get { place.name }
    set {
      place = place.renamed(newValue)
      if place.placeID == nil { alternateIDs = [] }
      choseStation = true
    }
  }

  /// Takes the pump over and leaves every number as it is.
  func choose(_ pick: StationPick) {
    place = pick.station
    alternateIDs = pick.alternateIDs
    choseStation = true
  }

  var stationKind: StationKind { StationKind(source) }
  var fuel: StationVisits.Fuel { StationVisits.Fuel(source: source, unit: unit, currency: currency) }
  var entryID: UUID? { original?.id }

  /// "₹104.50/L on 12 Dec", to compare with. It never changes the price in the form.
  var lastPaidHere: String? {
    guard let placeID = place.placeID else { return nil }
    return visits.lastFill(at: alternateIDs.union([placeID]), of: fuel, before: date, excluding: entryID).map { format.paid($0, today: context.today) }
  }

  // MARK: Result

  var isEditing: Bool { original != nil }
  var isElectric: Bool { source == .electric }
  var moment: Moment { original.map { Moment(date: date, timeZoneID: $0.moment.timeZoneID) } ?? context.moment(at: date) }

  var unit: QuantityUnit {
    if let original, original.source == source { return original.quantity.unit }
    return vehicle.vehicle.quantityUnit(for: source)
  }

  /// How full the drawing of the tank is.
  var level: Double {
    guard let amount = calculator.quantity, amount > 0 else { return 0 }
    return min(1, NSDecimalNumber(decimal: Quantity(amount, unit).canonical / capacity).doubleValue)
  }

  /// The real tank if it is known, otherwise the largest fill so far or a usual size.
  private var capacity: Decimal {
    let stored = source == vehicle.vehicle.primaryEnergy ? vehicle.vehicle.primaryCapacity : vehicle.vehicle.secondaryCapacity
    if let stored, stored.canonical > 0 { return stored.canonical }
    let usual: Decimal =
      switch (source.dimension, vehicle.vehicle.bodyType.isTwoWheeler) {
      case (.volume, true): 12
      case (.volume, false): 45
      case (.mass, _): 10
      case (.energy, true): 4
      case (.energy, false): 55
      }
    let largest = vehicle.analysis.history.energyEntries.filter { $0.source == source && !$0.isDeleted }.map(\.quantity.canonical).max()
    return max(largest ?? usual, 1)
  }

  var isReady: Bool {
    odometer.isReady && (calculator.quantity ?? 0) > 0 && calculator.unitPrice != nil && calculator.total != nil
  }

  /// The fill, and a record of the new odometer if there is one. Empty while something is missing.
  func records() -> [any VehicleRecord] {
    guard isReady, let reading = odometer.distance, let amount = calculator.quantity, let unitPrice = calculator.unitPrice,
      let paid = calculator.total
    else { return [] }
    var entry =
      original
      ?? EnergyEntry(
        vehicleID: vehicle.id, moment: moment, odometer: reading, source: source, quantity: Quantity(amount, unit),
        unitPrice: unitPrice, total: Money(paid, currency))
    entry.moment = moment
    entry.odometer = reading
    entry.source = source
    entry.quantity = Quantity(amount, unit)
    entry.unitPrice = unitPrice
    entry.total = Money(paid, currency)
    entry.calculatedField = calculator.calculated
    entry.isFull = isFull
    entry.missedPrevious = missedPrevious
    entry.place = place
    entry.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
    return [entry] + (odometer.replacement(for: vehicle.id).map { [$0] } ?? [])
  }
}
