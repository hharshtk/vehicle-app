#if DEBUG
import Foundation
import VehicleCore

/// Services, documents and payments at every stage.
extension FixtureScenario {
  public static let maintenance = FixtureScenario(
    id: "maintenance", title: "Maintenance", summary: "Plans just done, nearly due and overdue, by date and by distance, with their history."
  ) { garage in
    let car = garage.vehicle("Workshop", .suv, paint: "#C8102E", .diesel, odometer: 61_500, since: -720, tank: 60)
    garage.drive(car, Driving(every: 12, distance: 420...560, economy: 12.5...15, price: 88))
    let oil = garage.plan(car, .oil, every: 15_000, months: 12, startedOn: -720)
    let brakes = garage.plan(car, .brakes, every: 30_000, startedOn: -720)
    garage.plan(car, .tyres, every: 20_000, left: 700)
    garage.plan(car, .custom, named: "Cabin filter", months: 6, startedOn: garage.offset(of: garage.today.adding(months: -6)) + 10)
    garage.plan(car, .custom, named: "Coolant", months: 18, startedOn: garage.offset(of: garage.today.adding(months: -18)) - 21)
    garage.service(car, -410, "City Garage", 6_400, completing: [oil])
    garage.service(car, -230, "City Garage", 11_900, completing: [brakes], jobs: [.tyres], note: "Front and rear pads.")
    garage.service(car, -45, "Dealer workshop", 8_250, completing: [oil], jobs: [.brakes])
    garage.expense(car, -520, .repair, "New battery", "City Garage", 5_200, readsOdometer: true, warranty: garage.today.adding(days: -155))
    garage.expense(car, -95, .repair, "Water pump", "City Garage", 9_700, readsOdometer: true, warranty: garage.today.adding(months: 9))

    let motorcycle = garage.vehicle("Torque", .motorcycle, paint: "#1B1B1D", .petrol, odometer: 22_800, since: -400, tank: 14)
    garage.drive(motorcycle, Driving(every: 10, distance: 270...390, economy: 33...40, price: 104))
    garage.plan(motorcycle, .chain, every: 800, left: -250)
    let service = garage.plan(motorcycle, .oil, every: 5_000, months: 6, startedOn: -400)
    garage.service(motorcycle, -210, "Two Wheel Care", 1_450, completing: [service], jobs: [.chain])
    garage.service(motorcycle, -28, "Two Wheel Care", 1_600, completing: [service], jobs: [.chain, .brakes])
  }

  public static let insurance = FixtureScenario(
    id: "insurance", title: "Insurance and papers", summary: "Every kind of document: valid, ending soon, ended, renewed each year and without a date."
  ) { garage in
    let today = garage.today
    let car = garage.vehicle("Paperwork", .sedan, paint: "#1F3F8F", .petrol, odometer: 27_000, since: -1_100, tank: 45)
    garage.drive(car, Driving(every: 13, distance: 380...520, economy: 14.5...17.5, price: 98))
    // Paid three times, the first one just after the car was added.
    for (years, premium) in [(3, 15_900), (2, 14_200), (1, 13_100)] as [(Int, Decimal)] {
      garage.expense(car, garage.offset(of: today.adding(months: -12 * years)) + 7, .insurance, "Yearly insurance", "Safe Drive", premium)
    }
    garage.document(
      car, .insurance, "Safe Drive", number: "TEST-5518", from: today.adding(months: -12).adding(days: 7), until: today.adding(days: 7), premium: 13_100)
    garage.document(car, .inspection, "Test centre", number: "TEST-0417", until: today.adding(days: 1))
    garage.document(car, .roadTax, from: today.adding(months: -12), until: today, premium: 3_600)
    garage.document(car, .licence, number: "TEST-9930", until: today.adding(days: -3))
    garage.document(car, .registration, number: "TEST-1121", until: today.adding(months: 60))
    garage.document(car, .other, "Safe Drive", until: today.adding(days: 30)) { $0.title = "Extended warranty with roadside help abroad" }

    let scooter = garage.vehicle("Forgotten", .scooter, paint: "#F2B705", .petrol, odometer: 3_300, since: -200, tank: 5.2)
    garage.drive(scooter, Driving(every: 12, distance: 130...190, economy: 42...50, price: 104))
    garage.document(scooter, .insurance, "Safe Drive", until: nil)
    garage.document(scooter, .inspection, until: today.adding(months: -14))
  }

  public static let loans = FixtureScenario(
    id: "loans", title: "Loans", summary: "One paid by the bank with an extra payment, one by hand that is late, one just begun and one paid off."
  ) { garage in
    let car = garage.vehicle("Ruby", .suv, paint: "#C8102E", .petrol, odometer: 21_400, since: -660, tank: 50)
    garage.drive(car, Driving(every: 12, distance: 420...560, economy: 13...16, price: 101))
    let loan = garage.loan(car, "City Bank", 800_000, rate: 9, months: 60, startedMonthsAgo: 21, on: 5)
    garage.loanEntry(loan, .extra, -200, 40_000, fee: 800)

    let scooter = garage.vehicle("Hopper", .scooter, paint: "#F2B705", .petrol, odometer: 4_100, since: -230, tank: 5.2)
    garage.drive(scooter, Driving(every: 11, distance: 140...200, economy: 42...50, price: 104))
    // Every instalment but the last one that was due.
    garage.loan(
      scooter, "Friendly Finance and Vehicle Credit Cooperative", 90_000, rate: 14.5, months: 24, startedMonthsAgo: 7, on: 1, isAutomatic: false,
      paidByHand: 7)

    let hatchback = garage.vehicle("Breeze", .hatchback, paint: "#2563C9", .electric, odometer: 900, since: -20, tank: 40)
    garage.loan(hatchback, "", 1_250_000, rate: 8.75, months: 84, startedMonthsAgo: -1, on: 31)

    let motorcycle = garage.vehicle("Torque", .motorcycle, paint: "#1B1B1D", .petrol, odometer: 18_300, since: -500, tank: 14)
    garage.drive(motorcycle, Driving(every: 10, distance: 270...390, economy: 33...40, price: 104))
    let done = garage.loan(motorcycle, "City Bank", 150_000, rate: 11, months: 36, startedMonthsAgo: 30, on: 10) { $0.closingSteps = [.letter] }
    garage.loanEntry(done, .payoff, -14, 25_600, fee: 500)
  }

  public static let upcoming = FixtureScenario(
    id: "upcoming", title: "Reminders ahead", summary: "Documents, services and payments due in the next weeks. Nothing is overdue."
  ) { garage in
    let today = garage.today
    let car = garage.vehicle("Soon", .hatchback, paint: "#12857A", .petrol, odometer: 30_100, since: -300, tank: 37)
    garage.drive(car, Driving(every: 9, distance: 320...420, economy: 16...19, price: 104))
    garage.plan(car, .oil, months: 6, startedOn: garage.offset(of: today.adding(days: 3).adding(months: -6)))
    garage.plan(car, .brakes, months: 9, startedOn: garage.offset(of: today.adding(days: 14).adding(months: -9)) + 1)
    garage.plan(car, .tyres, every: 8_000, left: 900)
    garage.document(car, .inspection, until: today.adding(days: 1))
    garage.document(car, .insurance, "Safe Drive", number: "TEST-3071", until: today.adding(days: 7), premium: 11_800)
    garage.document(car, .roadTax, until: today.adding(days: 30))
    garage.settledPayment(car, "Ravi", "Car cleaning", .cleaning, 150, .weekly, next: 2)
    garage.settledPayment(car, "Station car park", "Parking space", .parking, 1_200, .monthly, next: 6)
    // Belongs to no single vehicle.
    garage.settledPayment(nil, "Roadside help", "Membership", .insurance, 900, .quarterly, next: 20)
  }

  public static let overdue = FixtureScenario(
    id: "overdue", title: "Everything overdue", summary: "Services past their date and distance, ended documents and unpaid months."
  ) { garage in
    let today = garage.today
    let car = garage.vehicle("Late", .van, paint: "#C8102E", .diesel, odometer: 74_000, since: -420, tank: 60)
    garage.drive(car, Driving(every: 10, distance: 350...480, economy: 11...13, price: 90))
    garage.plan(car, .oil, months: 12, startedOn: garage.offset(of: today.adding(months: -12)) - 18)
    garage.plan(car, .tyres, every: 9_000, left: -640)
    garage.document(car, .insurance, "Safe Drive", number: "TEST-6402", until: today.adding(days: -1), premium: 12_400)
    garage.document(car, .inspection, until: today.adding(days: -45))
    let monthly = RecurrenceRule(frequency: .monthly, start: today.adding(days: -5).adding(months: -7), anchorDay: today.adding(days: -5).day)
    garage.payment(car, "Station car park", "Parking space", .parking, 1_200, monthly, settledThrough: today.adding(days: -75))
    let weekly = RecurrenceRule(frequency: .weekly, start: today.adding(days: -66), anchorDay: today.adding(days: -66).day)
    garage.payment(car, "Ravi", "Car cleaning", .cleaning, 150, weekly, settledThrough: today.adding(days: -12))
  }
}

extension FixtureBuilder {
  /// Paid every time so far, and due again in this many days.
  fileprivate mutating func settledPayment(
    _ vehicle: Vehicle?, _ payee: String, _ purpose: String, _ category: ExpenseCategory, _ rupees: Decimal, _ frequency: PaymentFrequency, next days: Int
  ) {
    let next = today.adding(days: days)
    let start = frequency == .weekly ? next.adding(days: -7 * 8) : next.adding(months: -6)
    payment(
      vehicle, payee, purpose, category, rupees, RecurrenceRule(frequency: frequency, start: start, anchorDay: next.day), settledThrough: today)
  }
}
#endif
