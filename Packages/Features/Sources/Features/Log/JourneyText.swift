import Foundation
import VehicleCore

/// Puts one drive of the journey into words, so nobody has to work out what a number means.
struct JourneyText {
  /// "Distance driven"
  let title: String
  /// "450 km", the main figure. `nil` when the odometer readings do not give one.
  let distance: String?
  /// "in 13 days"
  let time: String
  /// Efficiency and cost, only when both ends of a tank were measured.
  let figures: [JourneyFigure]
  /// "8% further per litre than the 5 tanks before", only when the change means something.
  let change: Change?
  /// What the figures cover, or why there are none.
  let note: String?

  struct Change: Equatable {
    let text: String
    let isBetter: Bool
  }

  init(_ leg: Journey.Leg, vehicle: Vehicle, format: Format) {
    let isElectric = vehicle.primaryEnergy == .electric
    distance = leg.kilometers.map { format.distance($0, in: vehicle.distanceUnit) }
    title = distance == nil ? String(localized: "Distance unknown") : String(localized: "Distance driven")
    time = Self.time(leg.days, afterDistance: distance != nil, isElectric: isElectric)
    figures = leg.tank.map { Self.figures($0, vehicle: vehicle, format: format) } ?? []
    change = leg.tank?.comparison.map {
      Self.change($0, isElectric: isElectric, unit: vehicle.quantityUnit(for: vehicle.primaryEnergy).one, format)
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
    ([[title, distance, time].compactMap(\.self).joined(separator: " ")] + figures.map(\.spoken) + [change?.text, note].compactMap(\.self))
      .joined(separator: ", ")
  }

  // MARK: Fill-ups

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

  private static func time(_ days: Int, afterDistance: Bool, isElectric: Bool) -> String {
    switch (days, afterDistance) {
    case (0, _): String(localized: "on the same day", comment: "After a distance: 40 km on the same day")
    case (1, true): String(localized: "in 1 day", comment: "After a distance: 40 km in 1 day")
    case (_, true): String(localized: "in \(days) days", comment: "After a distance: 450 km in 13 days")
    case (1, false): isElectric ? String(localized: "1 day between charges") : String(localized: "1 day between fill-ups")
    case (_, false): isElectric ? String(localized: "\(days) days between charges") : String(localized: "\(days) days between fill-ups")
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
    return Change(text: text, isBetter: isBetter)
  }

  /// A tank with partial fills in it is longer than the drive it is shown on.
  private static func extent(_ tank: Journey.Tank, isElectric: Bool, _ distance: String) -> String {
    isElectric
      ? String(localized: "Efficiency and cost cover \(tank.refills) charges over \(distance)", comment: "The second value is a distance")
      : String(localized: "Efficiency and cost cover \(tank.refills) fill-ups over \(distance)", comment: "The second value is a distance")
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
