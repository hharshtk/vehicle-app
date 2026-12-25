#if DEBUG
import Foundation
import VehicleCore

/// A year of believable entries for trying things out, screenshots and speed checks. The same every time.
struct SampleGarage {
  let now: Moment
  let region: RegionDefaults
  private var random = Random(seed: 11)
  private(set) var records: [any VehicleRecord] = []

  /// Three vehicles that show what the app does.
  static func usual(now: Moment, region: RegionDefaults) -> [any VehicleRecord] {
    var garage = SampleGarage(now: now, region: region)
    garage.addHatchback()
    garage.addScooter()
    garage.addElectric()
    return garage.records
  }

  /// The first vehicle with only its latest fill-ups, to see a screen that has little to show.
  static func starting(now: Moment, region: RegionDefaults, fills: Int) -> [any VehicleRecord] {
    let records = usual(now: now, region: region)
    guard let vehicle = records.lazy.compactMap({ $0 as? Vehicle }).first else { return [] }
    let entries = records.compactMap { $0 as? EnergyEntry }.filter { $0.vehicleID == vehicle.id && $0.isFull }
    return [vehicle] + entries.sorted { $0.moment.date > $1.moment.date }.prefix(fills).map { $0 as any VehicleRecord }
  }

  /// What the journey cannot measure: a missed fill, a mistyped reading, partial fills, two fuels and an empty log.
  static func gaps(now: Moment, region: RegionDefaults) -> [any VehicleRecord] {
    var garage = SampleGarage(now: now, region: region)
    let start = garage.today.adding(days: -90)
    let typo = garage.vehicle("Typo", .sedan, paint: "#1F3F8F", .petrol, odometer: 20_000, on: start, tank: 40)
    garage.records.append(typo)
    for (days, odometer, liters, isFull, isMissed) in [
      (-88, 20_050, 32, true, false), (-76, 20_260, 12, false, false), (-70, 20_500, 18, true, false), (-58, 20_950, 24, true, false),
      (-46, 29_410, 30, true, false), (-34, 21_860, 30, true, false), (-22, 22_310, 30, true, false), (-8, 23_200, 31, true, true),
    ] as [(Int, Decimal, Decimal, Bool, Bool)] {
      garage.fillOnce(typo, days, .petrol, odometer, Quantity(liters, .liters), isFull: isFull, isMissed: isMissed)
    }
    garage.expense(typo, -40, .insurance, "Yearly insurance with roadside help and zero depreciation cover", "Safe Drive", 11_400)

    var both = garage.vehicle("Both", .hatchback, paint: "#12857A", .petrol, odometer: 5_000, on: start.adding(days: 1), tank: 35)
    both.secondaryEnergy = .cng
    garage.records.append(both)
    garage.fillOnce(both, -40, .petrol, 5_100, Quantity(20, .liters))
    garage.fillOnce(both, -30, .cng, 5_300, Quantity(8, .kilograms))
    garage.fillOnce(both, -12, .petrol, 5_640, Quantity(22, .liters))
    garage.records.append(garage.vehicle("New", .scooter, paint: "#C8102E", .petrol, odometer: 10, on: start.adding(days: 2), tank: 5))
    return garage.records
  }

  /// 10 vehicles with 500 entries each, the size the quality bar is measured with.
  static func large(now: Moment, region: RegionDefaults) -> [any VehicleRecord] {
    var garage = SampleGarage(now: now, region: region)
    for (index, type) in (0..<10).map({ ($0, BodyType.allCases[$0 % BodyType.allCases.count]) }) {
      garage.addBusy(index, type)
    }
    return garage.records
  }

  private init(now: Moment, region: RegionDefaults) {
    self.now = now
    self.region = region
  }

  private var today: CalendarDate { now.localDate }

  // MARK: The vehicles

  private mutating func addHatchback() {
    let start = today.adding(days: -366)
    let vehicle = vehicle("Ruby", .hatchback, paint: "#C8102E", .petrol, odometer: 41_236, on: start, tank: 37)
    fill(vehicle, from: start, odometer: 41_236, every: 13, distance: 390...520, economy: 16.4...19.2, price: 104.2, partialEvery: 7)
    var plan = ServicePlan(
      vehicleID: vehicle.id, item: .oil, everyDistance: distance(10_000), everyMonths: 12, startedOn: today.adding(days: -190),
      startedAt: reading(vehicle, -190))
    plan.id = UUID(namespace: vehicle.id, name: "oil")
    records += [
      vehicle, plan,
      ServicePlan(
        vehicleID: vehicle.id, item: .tyres, everyDistance: distance(40_000), startedOn: today.adding(days: -300),
        startedAt: distance(43_000)),
    ]

    let service = Expense(
      vehicleID: vehicle.id, moment: moment(-190, 11), category: .service, title: "", vendor: "City Garage", amount: money(6_850),
      odometer: plan.startedAt, note: "Next time: check the front brake pads.")
    records += [
      service, ServiceRecordItem(expenseID: service.id, planID: plan.id, item: .oil),
      ServiceRecordItem(expenseID: service.id, item: .brakes),
    ]
    expense(vehicle, -353, .insurance, "Yearly insurance", "Safe Drive", 11_400)
    expense(vehicle, -72, .repair, "New battery", "City Garage", 5_200, warranty: today.adding(months: 34))
    expense(vehicle, -140, .accessories, "Phone holder", "", 799)
    expense(vehicle, -98, .fines, "No parking", "", 500)
    for days in [-300, -244, -181, -120, -66, -21, -6] { expense(vehicle, days, .tolls, "", "Ring road", 185) }
    for days in [-280, -210, -155, -85, -40, -17, -3] { expense(vehicle, days, .parking, "", "Station car park", 60) }

    records += [
      VehicleDocument(
        vehicleID: vehicle.id, type: .insurance, provider: "Safe Drive", number: "SD-2291-7745-08",
        startsOn: today.adding(days: -353), expiresOn: today.adding(days: 12), premium: money(11_400)),
      VehicleDocument(vehicleID: vehicle.id, type: .inspection, number: "PX 40817", expiresOn: today.adding(days: 24)),
      VehicleDocument(vehicleID: vehicle.id, type: .registration, number: "R 118 2290 41", expiresOn: today.adding(months: 84)),
    ]
    // A cleaner on the 31st, paid until last month.
    let first = today.startOfMonth.adding(months: -8)
    cleaner(vehicle, "Ravi", 600, day: 31, from: first, paidThrough: today.startOfMonth.adding(days: -1))
  }

  private mutating func addScooter() {
    let start = today.adding(days: -240)
    let vehicle = vehicle("Minty", .scooter, paint: "#12857A", .petrol, odometer: 8_240, on: start, tank: 5.2)
    fill(vehicle, from: start, odometer: 8_240, every: 10, distance: 150...205, economy: 42...50, price: 104.2, partialEvery: 0)
    let serviced = reading(vehicle, -126)
    records += [
      vehicle,
      ServicePlan(
        vehicleID: vehicle.id, item: .oil, everyDistance: distance(3_000), everyMonths: 4, startedOn: today.adding(days: -126),
        startedAt: serviced),
      VehicleDocument(vehicleID: vehicle.id, type: .insurance, provider: "Safe Drive", expiresOn: today.adding(days: 141)),
    ]
    expense(vehicle, -126, .service, "", "Two Wheel Care", 1_150, odometer: serviced)
    expense(vehicle, -30, .accessories, "Helmet", "Rider Shop", 2_400)
  }

  private mutating func addElectric() {
    let start = today.adding(days: -150)
    let vehicle = vehicle("Big Blue", .suv, paint: "#1F3F8F", .electric, odometer: 3_120, on: start, tank: 60)
    records += [vehicle, VehicleDocument(vehicleID: vehicle.id, type: .insurance, provider: "Safe Drive", expiresOn: today.adding(days: 215))]
    fill(vehicle, from: start, odometer: 3_120, every: 6, distance: 150...240, economy: 5.7...6.9, price: 9.5, partialEvery: 0)
    expense(vehicle, -20, .cleaning, "Full wash", "Shine Bay", 450)
  }

  private mutating func addBusy(_ index: Int, _ type: BodyType) {
    let start = today.adding(days: -2_000)
    let vehicle = vehicle("Vehicle \(index + 1)", type, paint: ["#C8102E", "#1F3F8F", "#12857A", "#6B7280"][index % 4], .petrol, odometer: 1_000, on: start, tank: 40)
    records += [vehicle, ServicePlan(vehicleID: vehicle.id, item: .oil, everyDistance: distance(10_000), startedOn: start, startedAt: distance(1_000))]
    fill(vehicle, from: start, odometer: 1_000, every: 5, distance: 100...180, economy: 14...19, price: 100, partialEvery: 6)
    for day in stride(from: -1_990, to: 0, by: 20) { expense(vehicle, day, .parking, "", "Car park \(day)", 80) }
  }

  // MARK: Building blocks

  private mutating func vehicle(
    _ name: String, _ type: BodyType, paint: String, _ source: EnergySource, odometer: Decimal, on start: CalendarDate, tank: Decimal
  ) -> Vehicle {
    let units = source.dimension == .energy ? QuantityUnit.kilowattHours : region.volume
    let canonical = Quantity(tank, source.dimension == .energy ? .kilowattHours : .liters)
    let created = start.start(in: now.timeZone)
    return Vehicle(
      name: name, bodyType: type, paintHex: paint, primaryEnergy: source,
      primaryCapacity: Quantity((canonical.canonical / units.canonicalPerUnit).rounded(1), units), startingOdometer: distance(odometer),
      startedAt: Moment(date: start.start(in: now.timeZone), timeZoneID: now.timeZoneID), distanceUnit: region.distance,
      volumeUnit: region.volume, economyUnit: region.economy(for: source), currency: region.currency,
      stamp: Stamp(createdAt: created, updatedAt: created))
  }

  private mutating func fill(
    _ vehicle: Vehicle, from start: CalendarDate, odometer first: Decimal, every days: Int, distance step: ClosedRange<Double>,
    economy: ClosedRange<Double>, price firstPrice: Double, partialEvery: Int
  ) {
    let stations =
      vehicle.primaryEnergy == .electric
      ? [Station(name: "Home"), Station(name: "Home"), Station(name: "Mall charger", placeID: "sample-mall")]
      : [
        Station(name: "Lake Road Fuels", placeID: "sample-lake"), Station(name: "Hill Stop", placeID: "sample-hill"),
        Station(name: "Ring Road Fuels", placeID: "sample-ring"),
      ]
    var (day, odometer, price, count) = (start.adding(days: 2), Double(truncating: first as NSNumber) + random.next(in: 20...90), firstPrice, 0)
    var carried = 0.0
    while day < today {
      count += 1
      let covered = random.next(in: step)
      odometer += count == 1 ? 0 : covered
      carried += covered / random.next(in: economy)
      let isPartial = partialEvery > 0 && count.isMultiple(of: partialEvery)
      let canonical = isPartial ? carried * 0.4 : carried
      carried -= canonical
      price *= random.next(in: 0.988...1.014)

      let unit = vehicle.quantityUnit(for: vehicle.primaryEnergy)
      let perUnit = Decimal(price) * unit.canonicalPerUnit
      let unitPrice = (region.currency == "INR" ? perUnit : perUnit / 58).rounded(max(2, region.currency.minorDigits))
      let quantity = (Decimal(canonical) / unit.canonicalPerUnit).rounded(2)
      let offset = day.days(since: today)
      records.append(
        EnergyEntry(
          vehicleID: vehicle.id, moment: moment(offset, 8 + count % 11, count * 7 % 60), odometer: distance(Decimal(odometer).rounded(0)),
          source: vehicle.primaryEnergy, quantity: Quantity(quantity, unit), unitPrice: unitPrice,
          total: Money(quantity * unitPrice, region.currency), calculatedField: .total, isFull: !isPartial,
          station: stations[count % stations.count].name, stationPlaceID: stations[count % stations.count].placeID))
      day = day.adding(days: days + Int(random.next(in: -2...2)))
    }
  }

  private mutating func fillOnce(
    _ vehicle: Vehicle, _ days: Int, _ source: EnergySource, _ odometer: Decimal, _ quantity: Quantity, isFull: Bool = true, isMissed: Bool = false
  ) {
    records.append(
      EnergyEntry(
        vehicleID: vehicle.id, moment: moment(days, 9), odometer: distance(odometer), source: source, quantity: quantity, unitPrice: 100,
        total: Money(quantity.value * 100, region.currency), calculatedField: .total, isFull: isFull, missedPrevious: isMissed, station: "Hill Stop"))
  }

  private mutating func expense(
    _ vehicle: Vehicle, _ days: Int, _ category: ExpenseCategory, _ title: String, _ vendor: String, _ rupees: Decimal,
    odometer: Distance? = nil, warranty: CalendarDate? = nil
  ) {
    records.append(
      Expense(
        vehicleID: vehicle.id, moment: moment(days, 10 + abs(days) % 9, abs(days) * 13 % 60), category: category, title: title, vendor: vendor,
        amount: money(rupees), odometer: odometer, warrantyEnds: warranty))
  }

  private mutating func cleaner(_ vehicle: Vehicle, _ name: String, _ rupees: Decimal, day: Int, from start: CalendarDate, paidThrough last: CalendarDate) {
    let rule = RecurrenceRule(frequency: .monthly, start: start, anchorDay: day)
    let payment = RecurringPayment(vehicleID: vehicle.id, payee: name, purpose: "Car cleaning", category: .cleaning, amount: money(rupees), rule: rule)
    records.append(payment)
    for due in rule.dueDates(from: start, through: last) {
      let paid = Expense(
        vehicleID: vehicle.id, moment: moment(due.days(since: today), 9), category: .cleaning, title: "Car cleaning", vendor: name,
        amount: money(rupees))
      records += [
        paid,
        PaymentRecord(
          recurringPaymentID: payment.id, period: rule.period(of: due), dueOn: due, amount: money(rupees), paidOn: due, status: .paid,
          expenseID: paid.id),
      ]
    }
  }

  /// Halfway between the fill-ups before and after that day, so a service never contradicts them.
  private func reading(_ vehicle: Vehicle, _ days: Int) -> Distance {
    let fills = records.compactMap { $0 as? EnergyEntry }.filter { $0.vehicleID == vehicle.id }
    let day = today.adding(days: days)
    let before = fills.last { $0.moment.localDate < day }?.odometer ?? vehicle.startingOdometer
    let after = fills.first { $0.moment.localDate > day }?.odometer ?? before
    return Distance(((before.value + after.value) / 2).rounded(0), region.distance)
  }

  private func moment(_ days: Int, _ hour: Int, _ minute: Int = 0) -> Moment {
    let start = today.adding(days: days).start(in: now.timeZone)
    return Moment(date: start.addingTimeInterval(Double(hour * 3600 + minute * 60)), timeZoneID: now.timeZoneID)
  }

  /// The odometer figures above are kilometres. Miles get a round figure of their own.
  private func distance(_ kilometers: Decimal) -> Distance {
    Distance(region.distance.from(kilometers: kilometers).rounded(0), region.distance)
  }

  /// Amounts above are rupees. Other currencies get a similar everyday amount.
  private func money(_ rupees: Decimal) -> Money {
    Money(region.currency == "INR" ? rupees : (rupees / 58).rounded(0), region.currency)
  }

  private struct Random {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next(in range: ClosedRange<Double>) -> Double {
      state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return range.lowerBound + (range.upperBound - range.lowerBound) * Double(state >> 33) / Double(1 << 31)
    }
  }
}
#endif
