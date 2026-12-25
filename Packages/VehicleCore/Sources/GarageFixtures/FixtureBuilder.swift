#if DEBUG
import Foundation
import VehicleCore

/// Builds the records of a scenario so that they fit together.
///
/// Days count from today: -30 is 30 days ago. Distances are kilometres and amounts are rupees; both become the units and
/// the currency of the region. Every record gets its ID here, because a `UUID()` would be another one each time.
public struct FixtureBuilder {
  public let options: FixtureOptions
  public var random: FixtureRandom
  public private(set) var records: [any VehicleRecord] = []
  private let namespace: UUID
  private var idCount: UInt64 = 0

  init(scenario: String, options: FixtureOptions) {
    self.options = options
    random = FixtureRandom(seed: options.seed)
    let fixtures = UUID(uuid: (0x0D, 0x0F, 0x11, 0x1F, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, 1))
    namespace = UUID(namespace: fixtures, name: "\(scenario)-\(options.seed)")
  }

  public var today: CalendarDate { options.now.localDate }

  /// How many days from today a date is, for the methods below.
  public func offset(of date: CalendarDate) -> Int { date.days(since: today) }

  // MARK: Vehicles

  /// - Parameters:
  ///   - since: The day the owner started with the app.
  ///   - tank: Litres, kilograms or kilowatt-hours.
  @discardableResult
  public mutating func vehicle(
    _ name: String, _ type: BodyType, paint: String, _ source: EnergySource, odometer: Decimal, since days: Int, tank: Decimal? = nil,
    also change: (inout Vehicle) -> Void = { _ in }
  ) -> Vehicle {
    let region = options.region
    let start = Moment(date: today.adding(days: days).start(in: options.now.timeZone), timeZoneID: options.now.timeZoneID)
    var vehicle = Vehicle(
      id: nextID(), name: name, bodyType: type, paintHex: paint, primaryEnergy: source, startingOdometer: distance(odometer), startedAt: start,
      distanceUnit: region.distance, volumeUnit: region.volume, economyUnit: region.economy(for: source), currency: region.currency,
      stamp: Stamp(createdAt: start.date, updatedAt: start.date))
    vehicle.primaryCapacity = tank.map { capacity($0, vehicle.quantityUnit(for: source)) }
    change(&vehicle)
    records.append(vehicle)
    return vehicle
  }

  public func capacity(_ canonical: Decimal, _ unit: QuantityUnit) -> Quantity {
    Quantity((canonical / unit.canonicalPerUnit).rounded(1), unit)
  }

  // MARK: Fill-ups

  /// Uses the vehicle up to now and logs its fill-ups. See `Driving`.
  public mutating func drive(_ vehicle: Vehicle, _ driving: Driving) {
    let stations = driving.stations ?? (vehicle.primaryEnergy == .electric ? Self.chargers : Self.pumps)
    let currency = options.region.currency
    var day = vehicle.startedAt.localDate.adding(days: 2)
    var odometer = Double(truncating: vehicle.startingOdometer.kilometers as NSNumber).rounded() + random.next(in: 20...90)
    var (price, count, carried) = (driving.price, 0, 0.0)
    while day < today {
      count += 1
      let covered = random.next(in: driving.distance)
      if count > 1 { odometer += covered }

      var source = vehicle.primaryEnergy
      var used = covered / random.next(in: driving.economy)
      if let second = vehicle.secondaryEnergy, driving.secondEvery > 0, count.isMultiple(of: driving.secondEvery) {
        source = second
      } else {
        carried += used
        used = carried
      }
      // Someone else filled up in between and did not write it down.
      let isMissed = driving.missedEvery > 0 && count.isMultiple(of: driving.missedEvery)
      if isMissed { odometer += random.next(in: driving.distance) }

      let isPartial =
        source == vehicle.primaryEnergy
        && (driving.fullEvery > 0 ? !count.isMultiple(of: driving.fullEvery) : driving.partialEvery > 0 && count.isMultiple(of: driving.partialEvery))
      price *= random.next(in: driving.priceChange)

      let unit = vehicle.quantityUnit(for: source)
      let perUnit = Decimal(source == vehicle.primaryEnergy ? price : driving.secondPrice) * unit.canonicalPerUnit
      let unitPrice = local(perUnit).rounded(max(2, currency.minorDigits))
      var fill = FillCalculator(currency: currency)
      fill.enter(unitPrice, for: .unitPrice)
      if isPartial, let step = driving.partialAmount.map({ money($0).amount }) {
        let steps = (Decimal(carried * 0.6) / unit.canonicalPerUnit * unitPrice / step).rounded(0, .down)
        fill.enter(max(1, steps) * step, for: .total)
      } else {
        fill.enter((Decimal(isPartial ? carried * 0.4 : used) / unit.canonicalPerUnit).rounded(2), for: .quantity)
      }
      let quantity = Quantity(fill.quantity ?? 0, unit)
      if source == vehicle.primaryEnergy { carried = isPartial ? carried - Double(truncating: quantity.canonical as NSNumber) : 0 }

      if let replaced = driving.odometerReplacedAt, replaced == count {
        // Halfway to this fill-up, so the leg has a part on each odometer.
        let half = (covered / 2).rounded()
        let moment = moment(offset(of: day) - 1, 15)
        let kind = OdometerReading.Kind.replacement(oldFinal: distance(Decimal(odometer - half).rounded(0)), newStart: distance(0))
        append(OdometerReading(id: nextID(), vehicleID: vehicle.id, moment: moment, kind: kind), at: moment)
        odometer = half
      }

      let station = stations.isEmpty ? Station(name: "") : stations[count % stations.count]
      fillUp(
        EnergyEntry(
          id: nextID(), vehicleID: vehicle.id, moment: moment(offset(of: day), 8 + count % 11, count * 7 % 60),
          odometer: distance(Decimal(odometer).rounded(0)), source: source, quantity: quantity, unitPrice: unitPrice,
          total: Money(fill.total ?? 0, currency), calculatedField: fill.calculated, isFull: !isPartial, missedPrevious: isMissed,
          station: station.name, stationPlaceID: station.placeID))
      day = day.adding(days: driving.every + Int(random.next(in: -2.0...2.0)))
    }
  }

  /// One fill-up at 9:00, for scenarios where every figure matters. The price is 100.
  public mutating func fill(
    _ vehicle: Vehicle, _ days: Int, odometer: Decimal, _ quantity: Quantity, source: EnergySource? = nil, isFull: Bool = true,
    isMissed: Bool = false, station: Station = Station(name: "Hill Stop")
  ) {
    fillUp(
      EnergyEntry(
        id: nextID(), vehicleID: vehicle.id, moment: moment(days, 9), odometer: distance(odometer), source: source ?? vehicle.primaryEnergy,
        quantity: quantity, unitPrice: 100, total: Money(quantity.value * 100, options.region.currency), calculatedField: .total, isFull: isFull,
        missedPrevious: isMissed, station: station.name, stationPlaceID: station.placeID))
  }

  private mutating func fillUp(_ entry: EnergyEntry) { append(entry, at: entry.moment) }

  // MARK: Costs and services

  /// - Parameter readsOdometer: Adds the reading of that moment, between the entries before and after it.
  @discardableResult
  public mutating func expense(
    _ vehicle: Vehicle, _ days: Int, _ category: ExpenseCategory, _ title: String, _ vendor: String, _ rupees: Decimal,
    readsOdometer: Bool = false, warranty: CalendarDate? = nil, also change: (inout Expense) -> Void = { _ in }
  ) -> Expense {
    let moment = moment(days, 10 + abs(days) % 9, abs(days) * 13 % 60)
    var expense = Expense(
      id: nextID(), vehicleID: vehicle.id, moment: moment, category: category, title: title, vendor: vendor, amount: money(rupees),
      odometer: readsOdometer ? reading(vehicle, at: moment) : nil, warrantyEnds: warranty)
    change(&expense)
    append(expense, at: expense.moment)
    return expense
  }

  /// A visit to the garage. The plans it completes start again from there.
  public mutating func service(
    _ vehicle: Vehicle, _ days: Int, _ vendor: String, _ rupees: Decimal, completing plans: [ServicePlan] = [], jobs: [ServiceItem] = [],
    note: String = ""
  ) {
    let service = expense(vehicle, days, .service, "", vendor, rupees, readsOdometer: true) { $0.note = note }
    for plan in plans {
      append(ServiceRecordItem(id: nextID(), expenseID: service.id, planID: plan.id, item: plan.item, customName: plan.customName), at: service.moment)
    }
    for job in jobs { append(ServiceRecordItem(id: nextID(), expenseID: service.id, item: job), at: service.moment) }
  }

  /// A plan that starts on a day, with the reading of that day unless there is one.
  @discardableResult
  public mutating func plan(
    _ vehicle: Vehicle, _ item: ServiceItem, named name: String = "", every kilometers: Decimal? = nil, months: Int? = nil, startedOn days: Int,
    at odometer: Decimal? = nil
  ) -> ServicePlan {
    let plan = ServicePlan(
      id: nextID(), vehicleID: vehicle.id, item: item, customName: name, everyDistance: kilometers.map(distance), everyMonths: months,
      startedOn: today.adding(days: days), startedAt: odometer.map(distance) ?? reading(vehicle, at: moment(days, 11)))
    append(plan)
    return plan
  }

  /// A plan by distance that has this much left, or that is this far over when it is negative. Drive the vehicle first.
  @discardableResult
  public mutating func plan(_ vehicle: Vehicle, _ item: ServiceItem, named name: String = "", every kilometers: Decimal, left: Decimal) -> ServicePlan {
    let readings = dashboard(vehicle)
    let start = max(vehicle.startingOdometer.kilometers, (readings.last?.reading.kilometers ?? 0) - (kilometers - left))
    let day = readings.first { $0.reading.kilometers >= start }?.moment.localDate ?? today
    return plan(vehicle, item, named: name, every: kilometers, startedOn: offset(of: day), at: start)
  }

  // MARK: Documents and payments

  @discardableResult
  public mutating func document(
    _ vehicle: Vehicle, _ type: DocumentType, _ provider: String = "", number: String = "", from start: CalendarDate? = nil,
    until end: CalendarDate?, premium rupees: Decimal? = nil, also change: (inout VehicleDocument) -> Void = { _ in }
  ) -> VehicleDocument {
    var document = VehicleDocument(
      id: nextID(), vehicleID: vehicle.id, type: type, provider: provider, number: number, startsOn: start, expiresOn: end,
      premium: rupees.map(money))
    change(&document)
    append(document)
    return document
  }

  /// A payment that repeats, settled up to and including a day. The app's own rules make the periods and their expenses.
  ///
  /// - Parameter skipsEvery: Every how many periods one was skipped instead of paid.
  @discardableResult
  public mutating func payment(
    _ vehicle: Vehicle?, _ payee: String, _ purpose: String, _ category: ExpenseCategory, _ rupees: Decimal, _ rule: RecurrenceRule,
    settledThrough last: CalendarDate? = nil, skipsEvery: Int = 0
  ) -> RecurringPayment {
    let payment = RecurringPayment(
      id: nextID(), vehicleID: vehicle?.id, payee: payee, purpose: purpose, category: category, amount: money(rupees), rule: rule)
    append(payment)
    guard let last else { return payment }
    for (index, period) in payment.openPeriods([], through: last).enumerated() {
      if skipsEvery > 0, (index + 1).isMultiple(of: skipsEvery) {
        append(payment.skip(period))
        continue
      }
      let paidAt = moment(offset(of: period.dueOn), 9)
      var (record, expense) = payment.pay(period, at: paidAt)
      if expense != nil {
        let id = nextID()
        expense?.id = id
        record.expenseID = id
      }
      if let expense { append(expense, at: paidAt) }
      append(record, at: paidAt)
    }
    return payment
  }

  /// A loan whose first instalment was due this many months ago. By hand, the instalments of `paidByHand` are marked as paid.
  @discardableResult
  public mutating func loan(
    _ vehicle: Vehicle, _ lender: String, _ rupees: Decimal, rate: Decimal, months: Int, startedMonthsAgo ago: Int, on day: Int,
    isAutomatic: Bool = true, paidByHand: Int = 0, also change: (inout Loan) -> Void = { _ in }
  ) -> Loan {
    let first = CalendarDate.day(day, inMonthOf: today.adding(months: -ago))
    let principal = money(rupees)
    let instalment = LoanMath.instalment(principal: principal.amount, yearlyRate: rate, months: months) ?? 0
    var loan = Loan(
      id: nextID(), vehicleID: vehicle.id, lender: lender, principal: principal, instalment: Money(instalment, principal.currency),
      months: months, rate: rate, calculatedField: .instalment, firstDue: first, anchorDay: day, isAutomatic: isAutomatic, trackedFrom: first)
    change(&loan)
    append(loan)
    for line in LoanReport(loan, entries: [], today: first).lines.prefix(isAutomatic ? 0 : paidByHand) {
      append(loan.pay(line, on: line.dueOn), at: moment(offset(of: line.dueOn), 9))
    }
    return loan
  }

  public mutating func loanEntry(
    _ loan: Loan, _ kind: LoanEntry.Kind, _ days: Int, _ rupees: Decimal, fee: Decimal? = nil, effect: LoanEntry.Effect = .shorter
  ) {
    let entry = LoanEntry(
      id: nextID(), loanID: loan.id, kind: kind, on: today.adding(days: days), amount: money(rupees), fee: fee.map(money), effect: effect)
    append(entry, at: moment(days, 12))
  }

  public mutating func category(_ name: String, symbol: String) -> CustomCategory {
    let category = CustomCategory(id: nextID(), name: name, symbol: symbol)
    append(category)
    return category
  }

  /// A reading typed on its own.
  public mutating func odometer(_ vehicle: Vehicle, _ days: Int) {
    let moment = moment(days, 20)
    append(OdometerReading(id: nextID(), vehicleID: vehicle.id, moment: moment, kind: .manual(reading(vehicle, at: moment))), at: moment)
  }

  // MARK: Figures

  /// Never later than now, so something from today fits a phone that is opened at 6 in the morning.
  public func moment(_ days: Int, _ hour: Int, _ minute: Int = 0) -> Moment {
    let date = today.adding(days: days).start(in: options.now.timeZone).addingTimeInterval(Double(hour * 3600 + minute * 60))
    return Moment(date: min(date, options.now.date), timeZoneID: options.now.timeZoneID)
  }

  /// A whole number, as on a dashboard.
  public func distance(_ kilometers: Decimal) -> Distance {
    let unit = options.region.distance
    return Distance(unit.from(kilometers: kilometers).rounded(0), unit)
  }

  public func money(_ rupees: Decimal) -> Money {
    let currency = options.region.currency
    return Money(currency == "INR" ? rupees : max(1, local(rupees).rounded(0)), currency)
  }

  /// Other currencies get a similar everyday amount. This is no exchange rate.
  private func local(_ rupees: Decimal) -> Decimal { options.region.currency == "INR" ? rupees : rupees / 58 }

  /// What the dashboard showed, halfway between the entries around that moment, so it contradicts neither.
  public func reading(_ vehicle: Vehicle, at moment: Moment) -> Distance {
    let readings = dashboard(vehicle)
    let before = readings.last { $0.moment.date <= moment.date }?.reading ?? vehicle.startingOdometer
    let after = readings.first { $0.moment.date > moment.date }?.reading ?? before
    return Distance(((before.value + max(after.value, before.value)) / 2).rounded(0), options.region.distance)
  }

  /// Every reading of the vehicle so far, in order. A replaced odometer shows its last figure and then the new first one.
  private func dashboard(_ vehicle: Vehicle) -> [(moment: Moment, reading: Distance)] {
    var readings = [(moment: vehicle.startedAt, reading: vehicle.startingOdometer)]
    for record in records {
      switch record {
      case let entry as EnergyEntry where entry.vehicleID == vehicle.id: readings.append((entry.moment, entry.odometer))
      case let expense as Expense where expense.vehicleID == vehicle.id:
        if let odometer = expense.odometer { readings.append((expense.moment, odometer)) }
      case let reading as OdometerReading where reading.vehicleID == vehicle.id:
        switch reading.kind {
        case .manual(let value): readings.append((reading.moment, value))
        case .replacement(let oldFinal, let newStart):
          let before = Moment(date: reading.moment.date.addingTimeInterval(-1), timeZoneID: reading.moment.timeZoneID)
          readings += [(before, oldFinal), (reading.moment, newStart)]
        }
      default: break
      }
    }
    return readings.sorted { $0.moment.date < $1.moment.date }
  }

  // MARK: Records

  /// Entries were written down when they happened, and everything else yesterday, one after the other.
  private mutating func append(_ record: some VehicleRecord, at moment: Moment? = nil) {
    var record = record
    let created = moment?.date ?? options.now.date.addingTimeInterval(-86_400 + Double(records.count) / 10)
    record.stamp = Stamp(createdAt: created, updatedAt: created)
    records.append(record)
  }

  /// The scenario and the seed, then a number. Much faster than a derived ID for each of 5,000 entries.
  private mutating func nextID() -> UUID {
    idCount += 1
    let (n, c) = (namespace.uuid, withUnsafeBytes(of: idCount.bigEndian, Array.init))
    return UUID(uuid: (n.0, n.1, n.2, n.3, n.4, n.5, n.6, n.7, n.8, n.9, n.10, n.11, c[4], c[5], c[6], c[7]))
  }

  /// The IDs belong to `SampleStationSearch`, so the map knows these places.
  public static let pumps = [
    Station(name: "Lake Road Fuels", placeID: "sample-lake"), Station(name: "Hill Stop", placeID: "sample-hill"),
    Station(name: "Ring Road Fuels", placeID: "sample-ring"),
  ]
  public static let chargers = [Station(name: "Home"), Station(name: "Home"), Station(name: "Mall charger", placeID: "sample-mall")]
}

/// How a vehicle is used, from the day it was added until yesterday.
public struct Driving: Sendable {
  /// Days between fill-ups, two more or less.
  public var every: Int
  /// Kilometres between them.
  public var distance: ClosedRange<Double>
  /// Kilometres per litre, kilogram or kilowatt-hour.
  public var economy: ClosedRange<Double>
  /// Rupees per litre, kilogram or kilowatt-hour on the first day, and by how much it changes each time.
  public var price: Double
  public var priceChange = 0.988...1.014
  /// Each one of this many is partial. 0 is never.
  public var partialEvery = 0
  /// Only each one of this many is full. Takes the place of `partialEvery`.
  public var fullEvery = 0
  /// Partial fills are for a multiple of this many rupees, as in "500 please".
  public var partialAmount: Decimal?
  /// Before each one of this many, a fill-up was not logged. 0 is never.
  public var missedEvery = 0
  /// Each one of this many is the vehicle's second fuel, at its own price.
  public var secondEvery = 0
  public var secondPrice = 0.0
  /// The number of the fill-up before which the odometer was replaced.
  public var odometerReplacedAt: Int?
  /// Empty when the owner never notes where it was.
  public var stations: [Station]?

  public init(every: Int, distance: ClosedRange<Double>, economy: ClosedRange<Double>, price: Double, _ change: (inout Driving) -> Void = { _ in }) {
    (self.every, self.distance, self.economy, self.price) = (every, distance, economy, price)
    change(&self)
  }
}
#endif
