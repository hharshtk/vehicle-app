import Foundation
import VehicleCore

/// Puts one drive of the journey into words, so nobody has to work out what a number means.
///
/// `distance`, `time`, `odometer` and one short line are always there. The rest opens with a tap.
struct JourneyText {
  /// "Distance driven"
  let title: String
  /// "450 km", the main figure. `nil` when the odometer readings do not give one.
  let distance: String?
  /// "in 13 days"
  let time: String
  /// "10,100" and "10,550 km". `nil` when the odometer was replaced on the way.
  let odometer: Odometer?
  /// "Efficiency 17.9 km/L", or a few words on why it is not known.
  let summary: Summary?
  /// Efficiency and cost, only when both ends of a tank were measured.
  let figures: [JourneyFigure]
  /// Only when the change means something.
  let change: Change?
  /// What the figures cover, or why there are none.
  let note: String?

  struct Odometer: Equatable {
    let from: String
    let to: String
  }

  enum Summary: Equatable {
    case efficiency(JourneyFigure)
    case unknown(String)
  }

  struct Change: Equatable {
    /// "8% better"
    let short: String
    /// "8% further per litre than the 5 tanks before"
    let text: String
    let isBetter: Bool
  }

  /// Whether a tap has anything to add.
  var hasDetails: Bool { !figures.isEmpty || note != nil }

  init(_ leg: Journey.Leg, vehicle: Vehicle, format: Format) {
    let isElectric = vehicle.primaryEnergy == .electric
    distance = leg.kilometers.map { format.distance($0, in: vehicle.distanceUnit) }
    title = distance == nil ? String(localized: "Distance unknown") : String(localized: "Distance driven")
    time = Self.time(leg.days, afterDistance: distance != nil)
    figures = leg.tank.map { Self.figures($0, vehicle: vehicle, format: format) } ?? []
    change = leg.tank?.comparison.map {
      Self.change($0, isElectric: isElectric, unit: vehicle.quantityUnit(for: vehicle.primaryEnergy).one, format)
    }
    odometer = leg.odometer.map {
      Odometer(
        from: $0.from.unit == $0.to.unit ? format.number($0.from.value, 0...1) : format.distance($0.from), to: format.distance($0.to))
    }
    summary =
      if let gap = leg.gap {
        Self.shortReason(gap, isElectric: isElectric).map(Summary.unknown)
      } else {
        leg.tank.flatMap { format.economy($0.economy, in: vehicle.economyUnit) }
          .map { .efficiency(JourneyFigure(name: String(localized: "Efficiency"), value: $0)) }
      }
    note =
      if let gap = leg.gap {
        Self.reason(gap, isElectric: isElectric)
      } else if let tank = leg.tank, tank.refills > 1 {
        Self.extent(tank, isElectric: isElectric, format.distance(tank.economy.kilometers, in: vehicle.distanceUnit))
      } else {
        nil
      }
  }

  /// One sentence for VoiceOver, with the distance first.
  var spoken: String {
    let readings = odometer.map { String(localized: "Odometer from \($0.from) to \($0.to)", comment: "Read aloud") }
    return ([[title, distance, time].compactMap(\.self).joined(separator: " ")] + [readings].compactMap(\.self) + figures.map(\.spoken) + [change?.text, note].compactMap(\.self))
      .joined(separator: ", ")
  }

  // MARK: Months

  /// "About 889 km · ₹3,398 fuel · ₹305 other"
  static func summary(_ month: Journey.Month, vehicle: Vehicle, format: Format) -> String {
    func spent(_ totals: CurrencyTotals) -> String? {
      totals.all.contains { $0.minorUnits != 0 } ? format.money(totals, main: vehicle.currency) : nil
    }
    let isElectric = vehicle.primaryEnergy == .electric && vehicle.secondaryEnergy == nil
    return [
      month.kilometers.map {
        String(localized: "About \(format.distance($0, in: vehicle.distanceUnit))", comment: "A distance estimated for one month")
      },
      spent(month.fuel).map {
        isElectric ? String(localized: "\($0) charging", comment: "What an amount was spent on") : String(localized: "\($0) fuel", comment: "What an amount was spent on")
      },
      spent(month.other).map { String(localized: "\($0) other", comment: "What an amount was spent on") },
    ].compactMap(\.self).joined(separator: " · ")
  }

  // MARK: Fill-ups

  /// "for 26.47 L", after what was paid
  static func bought(_ entry: EnergyEntry, format: Format) -> String {
    String(localized: "for \(format.quantity(entry.quantity))", comment: "After an amount paid: ₹2,500 for 26 L")
  }

  /// "₹95.89 per litre"
  static func price(_ entry: EnergyEntry, format: Format) -> String {
    String(localized: "\(format.unitPrice(entry.unitPrice, entry.total.currency)) per \(entry.quantity.unit.one)", comment: "A price, then litre or gallon")
  }

  /// What sets a fill-up apart: the fuel when there are two, and that it was partial.
  static func remark(_ entry: EnergyEntry, vehicle: Vehicle) -> String {
    [vehicle.secondaryEnergy == nil ? nil : entry.source.name, entry.isFull ? nil : level(entry)].compactMap(\.self).joined(separator: " · ")
  }

  /// "Full tank" or "Partial fill"
  static func level(_ entry: EnergyEntry) -> String {
    switch (entry.source == .electric, entry.isFull) {
    case (false, true): String(localized: "Full tank")
    case (false, false): String(localized: "Partial fill")
    case (true, true): String(localized: "To usual level", comment: "After Charge: charged as far as the owner usually does")
    case (true, false): String(localized: "Partial charge")
    }
  }

  static func figures(_ entry: EnergyEntry, vehicle: Vehicle, format: Format) -> [JourneyFigure] {
    let fuel =
      if vehicle.secondaryEnergy != nil {
        entry.source.name
      } else {
        entry.source == .electric ? String(localized: "Energy", comment: "Label of kilowatt-hours charged") : String(localized: "Fuel")
      }
    return [
      JourneyFigure(name: String(localized: "Paid", comment: "Label of an amount"), value: format.money(entry.total)),
      JourneyFigure(name: fuel, value: format.quantity(entry.quantity)),
      JourneyFigure(name: entry.quantity.unit.priceLabel, value: format.unitPrice(entry.unitPrice, entry.total.currency)),
    ]
  }

  // MARK: Drives

  private static func time(_ days: Int, afterDistance: Bool) -> String {
    switch (days, afterDistance) {
    case (0, _): String(localized: "on the same day", comment: "After a distance: 40 km on the same day")
    case (1, true): String(localized: "in 1 day", comment: "After a distance: 40 km in 1 day")
    case (_, true): String(localized: "in \(days) days", comment: "After a distance: 450 km in 13 days")
    case (1, false): String(localized: "over 1 day", comment: "After: distance unknown")
    case (_, false): String(localized: "over \(days) days", comment: "After: distance unknown")
    }
  }

  private static func figures(_ tank: Journey.Tank, vehicle: Vehicle, format: Format) -> [JourneyFigure] {
    let isElectric = vehicle.primaryEnergy == .electric
    var figures: [JourneyFigure] = []
    if let economy = format.economy(tank.economy, in: vehicle.economyUnit) {
      figures.append(
        JourneyFigure(name: isElectric ? String(localized: "Energy efficiency") : String(localized: "Fuel efficiency"), value: economy))
    }
    if let cost = tank.cost {
      // Energy alone. Service and insurance are not in it, so it is not called the cost of driving.
      let name =
        switch (isElectric, vehicle.distanceUnit) {
        case (false, .kilometers): String(localized: "Fuel cost per km")
        case (false, .miles): String(localized: "Fuel cost per mile")
        case (true, .kilometers): String(localized: "Charging cost per km")
        case (true, .miles): String(localized: "Charging cost per mile")
        }
      figures.append(JourneyFigure(name: name, value: format.costPerDistanceValue(cost, in: vehicle.distanceUnit)))
    }
    return figures
  }

  /// Says what is compared with what. "The tanks before" are those before this one, not the newest.
  private static func change(_ comparison: Journey.Comparison, isElectric: Bool, unit: String, _ format: Format) -> Change {
    let (percent, count) = (format.percent(abs(comparison.change)), comparison.tanks)
    let isBetter = comparison.change > 0
    let text =
      switch (isElectric, isBetter, count == 1) {
      case (false, true, true): String(localized: "\(percent) further per \(unit) than the tank before", comment: "A percentage, then litre or gallon")
      case (false, true, false): String(localized: "\(percent) further per \(unit) than the \(count) tanks before", comment: "A percentage, then litre or gallon")
      case (false, false, true): String(localized: "\(percent) less far per \(unit) than the tank before", comment: "A percentage, then litre or gallon")
      case (false, false, false): String(localized: "\(percent) less far per \(unit) than the \(count) tanks before", comment: "A percentage, then litre or gallon")
      case (true, true, true): String(localized: "\(percent) further per \(unit) than the charge before", comment: "A percentage, then kWh")
      case (true, true, false): String(localized: "\(percent) further per \(unit) than the \(count) charges before", comment: "A percentage, then kWh")
      case (true, false, true): String(localized: "\(percent) less far per \(unit) than the charge before", comment: "A percentage, then kWh")
      case (true, false, false): String(localized: "\(percent) less far per \(unit) than the \(count) charges before", comment: "A percentage, then kWh")
      }
    let short =
      isBetter
      ? String(localized: "\(percent) better", comment: "Fuel efficiency") : String(localized: "\(percent) lower", comment: "Fuel efficiency")
    return Change(short: short, text: text, isBetter: isBetter)
  }

  /// A tank with partial fills in it is longer than the drive it is shown on.
  private static func extent(_ tank: Journey.Tank, isElectric: Bool, _ distance: String) -> String {
    isElectric
      ? String(localized: "Efficiency and cost cover \(tank.refills) charges over \(distance)", comment: "The second value is a distance")
      : String(localized: "Efficiency and cost cover \(tank.refills) fill-ups over \(distance)", comment: "The second value is a distance")
  }

  private static func shortReason(_ gap: Journey.Gap, isElectric: Bool) -> String? {
    switch gap {
    case .partialFill: isElectric ? String(localized: "Efficiency comes with the next full charge") : String(localized: "Efficiency comes with the next full tank")
    case .missedFill: isElectric ? String(localized: "Efficiency unknown, a charge is missing") : String(localized: "Efficiency unknown, a fill-up is missing")
    case .odometer: String(localized: "Odometer readings do not match")
    case .sameReading: String(localized: "Odometer did not change")
    case .noFullTankBefore: String(localized: "Efficiency is measured from here on")
    case .twoFuels: nil
    }
  }

  private static func reason(_ gap: Journey.Gap, isElectric: Bool) -> String? {
    switch gap {
    case .partialFill:
      isElectric
        ? String(localized: "Partial charge: its efficiency is counted with the next full one")
        : String(localized: "Partial fill: its efficiency is counted with the next full tank")
    case .missedFill:
      isElectric
        ? String(localized: "A charge was not logged, so efficiency is unknown") : String(localized: "A fill-up was not logged, so efficiency is unknown")
    case .odometer:
      isElectric
        ? String(localized: "The odometer readings do not match. Check them in both charges.")
        : String(localized: "The odometer readings do not match. Check them in both fill-ups.")
    case .sameReading:
      isElectric
        ? String(localized: "Both charges have the same odometer reading.") : String(localized: "Both fill-ups have the same odometer reading.")
    case .noFullTankBefore:
      isElectric
        ? String(localized: "Efficiency is measured from this charge on") : String(localized: "Efficiency is measured from this full tank on")
    case .twoFuels: nil  // The note above the journey says it once.
    }
  }
}
