#if DEBUG
import Foundation
import VehicleCore

/// People who use the app the way it is meant.
extension FixtureScenario {
  public static let regular = FixtureScenario(
    id: "regular", title: "Regular driver", summary: "One car and one tidy year. Nothing is overdue."
  ) { garage in
    let car = garage.vehicle("Daily", .sedan, paint: "#6B7280", .petrol, odometer: 18_400, since: -365, tank: 55) {
      $0.year = 2022
      $0.registration = "TEST 1204"
    }
    garage.drive(car, Driving(every: 11, distance: 340...480, economy: 14.5...17.5, price: 104) { $0.partialEvery = 9 })
    let oil = garage.plan(car, .oil, every: 15_000, months: 12, startedOn: -365)
    garage.service(car, -110, "City Garage", 7_200, completing: [oil], jobs: [.brakes])
    garage.expense(car, -200, .insurance, "Yearly insurance", "Safe Drive", 12_600)
    garage.document(
      car, .insurance, "Safe Drive", number: "TEST-7745", from: garage.today.adding(days: -200), until: garage.today.adding(days: 165), premium: 12_600)
    for days in stride(from: -350, to: 0, by: 24) { garage.expense(car, days, .tolls, "", "Ring road", 185) }
    for days in stride(from: -341, to: 0, by: 37) { garage.expense(car, days, .parking, "", "Station car park", 60) }
  }

  /// The one for screenshots and most UI tests, so its figures should stay as they are.
  public static let sample = FixtureScenario(
    id: "sample", title: "Three vehicles", summary: "A hatchback, a scooter and an electric SUV, with something due."
  ) { garage in
    garage.addHatchback()
    garage.addScooter()
    garage.addElectric()
  }

  public static let fleet = FixtureScenario(
    id: "fleet", title: "Large family", summary: "Every body type and energy source, a hybrid, a second currency and one archived vehicle."
  ) { garage in
    let foreign: Currency = garage.options.region.currency == "EUR" ? "USD" : "EUR"
    let (monthly, archivedAt) = (garage.distance(900), garage.moment(-3, 18).date)
    let hatchback = garage.vehicle("Pepper", .hatchback, paint: "#C8102E", .petrol, odometer: 32_000, since: -300, tank: 37)
    garage.drive(hatchback, Driving(every: 12, distance: 300...450, economy: 16...19, price: 104))
    let hybrid = garage.vehicle("Whisper", .sedan, paint: "#F4F4F2", .petrol, odometer: 9_500, since: -260, tank: 43) { $0.isHybrid = true }
    garage.drive(hybrid, Driving(every: 16, distance: 500...760, economy: 22...26, price: 104))
    let suv = garage.vehicle("Volt", .suv, paint: "#1F3F8F", .electric, odometer: 4_100, since: -220, tank: 60)
    garage.drive(suv, Driving(every: 6, distance: 150...240, economy: 5.7...6.9, price: 9.5))
    let pickup = garage.vehicle("Mule", .pickup, paint: "#12857A", .diesel, odometer: 88_200, since: -280, tank: 76)
    garage.drive(pickup, Driving(every: 14, distance: 400...620, economy: 10...12.5, price: 90))
    garage.expense(pickup, -64, .tolls, "Mountain tunnel", "", 900) { $0.amount = Money(18, foreign) }
    let van = garage.vehicle("Parcel", .van, paint: "#F2B705", .petrol, odometer: 51_000, since: -240, tank: 45) {
      $0.secondaryEnergy = .cng
      $0.secondaryCapacity = Quantity(12, .kilograms)
      $0.expectedMonthlyDistance = monthly
    }
    garage.drive(van, Driving(every: 8, distance: 140...200, economy: 17...21, price: 104) { ($0.secondEvery, $0.secondPrice) = (2, 78) })
    let motorcycle = garage.vehicle("Comet", .motorcycle, paint: "#1B1B1D", .petrol, odometer: 14_300, since: -200, tank: 13)
    garage.drive(motorcycle, Driving(every: 11, distance: 260...380, economy: 34...41, price: 104))
    let scooter = garage.vehicle("Zip", .scooter, paint: "#7A3E9D", .electric, odometer: 900, since: -120, tank: 3.7)
    garage.drive(scooter, Driving(every: 4, distance: 50...80, economy: 28...34, price: 9.5))
    let old = garage.vehicle("Old Taxi", .sedan, paint: "#A7ABB0", .lpg, odometer: 164_000, since: -330, tank: 55) {
      $0.archivedAt = archivedAt
    }
    garage.drive(old, Driving(every: 13, distance: 300...420, economy: 9...11, price: 62))
    for (vehicle, days) in [(hatchback, 48), (hybrid, 131), (suv, 215), (pickup, 74), (van, 19), (motorcycle, 260), (scooter, 301)] {
      garage.document(vehicle, .insurance, "Safe Drive", until: garage.today.adding(days: days))
    }
  }

  public static let history = FixtureScenario(
    id: "history", title: "Eight years", summary: "One car since the beginning: every service and policy, and an odometer that was replaced."
  ) { garage in
    let start = garage.offset(of: garage.today.adding(months: -96))
    let car = garage.vehicle("Old Faithful", .hatchback, paint: "#1F3F8F", .diesel, odometer: 12, since: start, tank: 50)
    garage.drive(
      car,
      Driving(every: 14, distance: 380...520, economy: 17...21, price: 62) {
        ($0.priceChange, $0.partialEvery, $0.missedEvery, $0.odometerReplacedAt) = (0.99...1.0135, 11, 37, 118)
      })
    let oil = garage.plan(car, .oil, every: 15_000, months: 12, startedOn: start)
    let tyres = garage.plan(car, .tyres, every: 50_000, startedOn: start)
    let club = garage.category("Car club", symbol: "person.3.fill")
    for year in 1...8 {
      // The last one was not long ago, so this year is nearly free of worries.
      let days = garage.offset(of: garage.today.adding(months: -96 + 12 * year)) - 25
      let isTyreYear = year.isMultiple(of: 3)
      garage.service(
        car, days, year < 5 ? "Dealer workshop" : "City Garage", Decimal(5_200 + 450 * year + (isTyreYear ? 21_000 : 0)),
        completing: isTyreYear ? [oil, tyres] : [oil], jobs: year.isMultiple(of: 2) ? [.brakes] : [])
      garage.expense(car, days + 6, .insurance, "Yearly insurance", "Safe Drive", Decimal(14_500 - 700 * year))
      garage.expense(car, days + 9, .custom(club.id), "Membership", "", 1_500)
      garage.expense(car, days - 120, .cleaning, "Full wash", "Shine Bay", 450)
    }
    garage.expense(car, start + 900, .repair, "New battery", "City Garage", 5_200, warranty: garage.today.adding(days: start + 1_995))
    garage.expense(car, start + 2_100, .repair, "Clutch", "City Garage", 18_400, readsOdometer: true, warranty: garage.today.adding(months: 5))
    for days in stride(from: start + 190, to: 0, by: 365) { garage.odometer(car, days) }
    let first = garage.today.startOfMonth.adding(months: -30)
    garage.payment(
      car, "Station car park", "Parking space", .parking, 1_200, RecurrenceRule(frequency: .monthly, start: first, anchorDay: 1),
      settledThrough: garage.today, skipsEvery: 12)
    garage.document(
      car, .insurance, "Safe Drive", number: "TEST-0096", from: garage.today.adding(days: -19), until: garage.today.adding(days: 346), premium: 8_900)
    garage.document(car, .registration, number: "TEST-1808", until: garage.today.adding(months: 84))
  }
}

extension FixtureBuilder {
  fileprivate mutating func addHatchback() {
    let ruby = vehicle("Ruby", .hatchback, paint: "#C8102E", .petrol, odometer: 41_236, since: -366, tank: 52)
    drive(ruby, Driving(every: 13, distance: 390...520, economy: 16.4...19.2, price: 104.2) { $0.partialEvery = 7 })
    let oil = plan(ruby, .oil, every: 10_000, months: 12, startedOn: -190)
    plan(ruby, .tyres, every: 40_000, startedOn: -300, at: 43_000)
    service(ruby, -190, "City Garage", 6_850, completing: [oil], jobs: [.brakes], note: "Next time: check the front brake pads.")
    expense(ruby, -353, .insurance, "Yearly insurance", "Safe Drive", 11_400)
    expense(ruby, -72, .repair, "New battery", "City Garage", 5_200, warranty: today.adding(months: 34))
    expense(ruby, -140, .accessories, "Phone holder", "", 799)
    expense(ruby, -98, .fines, "No parking", "", 500)
    for days in [-300, -244, -181, -120, -66, -21, -6] { expense(ruby, days, .tolls, "", "Ring road", 185) }
    for days in [-280, -210, -155, -85, -40, -17, -3] { expense(ruby, days, .parking, "", "Station car park", 60) }

    document(
      ruby, .insurance, "Safe Drive", number: "SD-2291-7745-08", from: today.adding(days: -353), until: today.adding(days: 12), premium: 11_400)
    document(ruby, .inspection, number: "PX 40817", until: today.adding(days: 24))
    document(ruby, .registration, number: "R 118 2290 41", until: today.adding(months: 84))
    // A cleaner on the 31st, paid until last month.
    payment(
      ruby, "Ravi", "Car cleaning", .cleaning, 600, RecurrenceRule(frequency: .monthly, start: today.startOfMonth.adding(months: -8), anchorDay: 31),
      settledThrough: today.startOfMonth.adding(days: -1))
  }

  fileprivate mutating func addScooter() {
    let minty = vehicle("Minty", .scooter, paint: "#12857A", .petrol, odometer: 8_240, since: -240, tank: 5.2)
    drive(minty, Driving(every: 10, distance: 150...205, economy: 42...50, price: 104.2))
    plan(minty, .oil, every: 3_000, months: 4, startedOn: -126)
    document(minty, .insurance, "Safe Drive", until: today.adding(days: 141))
    expense(minty, -126, .service, "", "Two Wheel Care", 1_150, readsOdometer: true)
    expense(minty, -30, .accessories, "Helmet", "Rider Shop", 2_400)
  }

  fileprivate mutating func addElectric() {
    let blue = vehicle("Big Blue", .suv, paint: "#1F3F8F", .electric, odometer: 3_120, since: -150, tank: 60)
    document(blue, .insurance, "Safe Drive", until: today.adding(days: 215))
    drive(blue, Driving(every: 6, distance: 150...240, economy: 5.7...6.9, price: 9.5))
    expense(blue, -20, .cleaning, "Full wash", "Shine Bay", 450)
  }
}
#endif
