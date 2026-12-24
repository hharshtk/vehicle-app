import Foundation
import Observation
import VehicleCore

/// Insurance, a licence or another document while it is typed.
@MainActor @Observable
final class DocumentDraft {
  static let reminderChoices = [60, 30, 14, 7, 3, 1]

  let vehicleID: UUID
  let photo: PhotoInput
  var type: DocumentType
  var title = ""
  var provider = ""
  var number = ""
  var startsOn: CalendarDate?
  var expiresOn: CalendarDate?
  var premium = ""
  var currency: Currency
  var reminderDays: Set<Int>
  var note = ""

  private let original: VehicleDocument?
  private let format: Format

  init(_ vehicle: Vehicle, type: DocumentType = .insurance, editing document: VehicleDocument? = nil, photo: PhotoInput = PhotoInput(), format: Format) {
    vehicleID = document?.vehicleID ?? vehicle.id
    original = document
    self.photo = photo
    self.format = format
    self.type = document?.type ?? type
    currency = document?.premium?.currency ?? vehicle.currency
    reminderDays = Set(document?.reminderDays ?? [30, 7, 1])
    if let document {
      (title, provider, number, note) = (document.title, document.provider, document.number, document.note)
      (startsOn, expiresOn) = (document.startsOn, document.expiresOn)
      premium = document.premium.map { format.editable($0.amount, $0.currency.minorDigits) } ?? ""
    }
  }

  var isEditing: Bool { original != nil }

  var datesAreInOrder: Bool {
    guard let startsOn, let expiresOn else { return true }
    return startsOn <= expiresOn
  }

  /// Something must make it worth keeping: a date, a number, a provider or a photo.
  var isReady: Bool {
    let premiumIsFine = premium.trimmingCharacters(in: .whitespaces).isEmpty || format.decimal(from: premium) != nil
    let hasContent = expiresOn != nil || !number.isEmpty || !provider.isEmpty || !photo.isEmpty
    return datesAreInOrder && premiumIsFine && hasContent && (type != .other || !title.trimmingCharacters(in: .whitespaces).isEmpty)
  }

  func document() -> VehicleDocument? {
    guard isReady else { return nil }
    func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    var document = original ?? VehicleDocument(vehicleID: vehicleID, type: type)
    document.type = type
    (document.title, document.provider) = (type == .other ? trimmed(title) : "", trimmed(provider))
    (document.number, document.note) = (trimmed(number), trimmed(note))
    (document.startsOn, document.expiresOn) = (startsOn, expiresOn)
    document.premium = format.decimal(from: premium).map { Money($0, currency) }
    document.reminderDays = reminderDays.sorted(by: >)
    return document
  }
}

/// "Oil every 10,000 km or 12 months" while it is typed.
@MainActor @Observable
final class PlanDraft {
  static let monthChoices = [3, 6, 12, 24, 36]

  let vehicle: VehicleSnapshot
  var item: ServiceItem { didSet { if item != oldValue && !isEditing { suggest() } } }
  var name = ""
  var everyDistance = ""
  var everyMonths: Int?
  var lastDoneOn: CalendarDate
  var lastDoneAt = ""

  private let original: ServicePlan?
  private let format: Format

  init(_ vehicle: VehicleSnapshot, editing plan: ServicePlan? = nil, context: AppContext, format: Format) {
    self.vehicle = vehicle
    self.format = format
    original = plan
    item = plan?.item ?? .oil
    lastDoneOn = plan?.startedOn ?? context.today
    if let plan {
      name = plan.customName
      everyDistance = plan.everyDistance.map { format.editable($0.value(in: unit).rounded(1)) } ?? ""
      everyMonths = plan.everyMonths
      lastDoneAt = format.editable(plan.startedAt.value(in: unit).rounded(1))
    } else {
      lastDoneAt = vehicle.analysis.odometer.map { format.editable($0.value(in: unit).rounded(0, .down)) } ?? ""
      suggest()
    }
  }

  var isEditing: Bool { original != nil }
  var unit: DistanceUnit { vehicle.vehicle.distanceUnit }

  /// Usual figures to start from. The form says where the exact ones are.
  private func suggest() {
    let isSmall = vehicle.vehicle.bodyType.isTwoWheeler
    let (kilometers, miles, months): (Decimal?, Decimal?, Int?) =
      switch item {
      case .oil: isSmall ? (3_000, 2_000, 6) : (10_000, 6_000, 12)
      case .tyres: isSmall ? (20_000, 12_000, nil) : (40_000, 25_000, nil)
      case .brakes: isSmall ? (10_000, 6_000, 12) : (20_000, 12_000, 24)
      case .chain: (800, 500, nil)
      case .custom: (nil, nil, 12)
      }
    everyDistance = (unit == .miles ? miles : kilometers).map { format.editable($0) } ?? ""
    everyMonths = months
  }

  private var distance: Decimal? { format.decimal(from: everyDistance).flatMap { $0 > 0 ? $0 : nil } }

  var isReady: Bool {
    (distance != nil || (everyDistance.isEmpty && everyMonths != nil)) && format.decimal(from: lastDoneAt) != nil
      && (item != .custom || !name.trimmingCharacters(in: .whitespaces).isEmpty)
  }

  func plan() -> ServicePlan? {
    guard isReady, let reading = format.decimal(from: lastDoneAt) else { return nil }
    var plan = original ?? ServicePlan(vehicleID: vehicle.id, item: item, startedOn: lastDoneOn, startedAt: Distance(reading, unit))
    plan.item = item
    plan.customName = item == .custom ? name.trimmingCharacters(in: .whitespacesAndNewlines) : ""
    // What was typed stays as it was typed, also after the vehicle's unit changed.
    if plan.everyDistance?.value(in: unit).rounded(1) != distance { plan.everyDistance = distance.map { Distance($0, unit) } }
    plan.everyMonths = everyMonths
    plan.startedOn = lastDoneOn
    if plan.startedAt.value(in: unit).rounded(1) != reading { plan.startedAt = Distance(reading, unit) }
    return plan
  }
}

/// A car cleaner, a parking space or another recurring payment while it is typed.
@MainActor @Observable
final class PaymentDraft {
  /// `nil` for a payment that belongs to no single vehicle.
  var vehicleID: UUID?
  var payee = ""
  var purpose = ""
  var amount = ""
  var currency: Currency
  var category: ExpenseCategory
  var frequency: PaymentFrequency
  var firstDue: CalendarDate {
    didSet { if !canBeLastDay { isLastDay = false } }
  }
  /// Always the last day of the month, whatever its number.
  var isLastDay = false

  private let original: RecurringPayment?
  private let format: Format

  init(_ vehicle: Vehicle, editing payment: RecurringPayment? = nil, context: AppContext, format: Format) {
    original = payment
    self.format = format
    vehicleID = payment == nil ? vehicle.id : payment?.vehicleID
    currency = payment?.amount.currency ?? vehicle.currency
    category = payment?.category ?? .cleaning
    frequency = payment?.rule.frequency ?? .monthly
    firstDue = payment?.rule.start ?? context.today
    if let payment {
      (payee, purpose) = (payment.payee, payment.purpose)
      amount = format.editable(payment.amount.amount, payment.amount.currency.minorDigits)
      isLastDay = payment.rule.anchorDay > firstDue.day
    }
  }

  var isEditing: Bool { original != nil }

  /// Offered on the 28th, 29th or 30th when that is the last day of its month. The 31st always means the last day.
  var canBeLastDay: Bool { frequency != .weekly && firstDue.day < 31 && firstDue.adding(days: 1).day == 1 }

  private var rule: RecurrenceRule {
    RecurrenceRule(frequency: frequency, start: firstDue, anchorDay: isLastDay && canBeLastDay ? 31 : firstDue.day)
  }

  /// The dates after the first one, so a clamped month is no surprise.
  var laterDates: [CalendarDate] {
    var dates: [CalendarDate] = []
    var date = firstDue
    for _ in 1...3 {
      date = rule.nextDueDate(onOrAfter: date.adding(days: 1))
      dates.append(date)
    }
    return dates
  }

  var isReady: Bool {
    (format.decimal(from: amount) ?? 0) > 0 && !payee.trimmingCharacters(in: .whitespaces).isEmpty
  }

  func payment() -> RecurringPayment? {
    guard isReady, let paid = format.decimal(from: amount) else { return nil }
    let money = Money(paid, currency)
    var payment = original ?? RecurringPayment(payee: "", category: category, amount: money, rule: rule)
    payment.vehicleID = vehicleID
    payment.payee = payee.trimmingCharacters(in: .whitespacesAndNewlines)
    payment.purpose = purpose.trimmingCharacters(in: .whitespacesAndNewlines)
    payment.category = category
    payment.amount = money
    payment.rule = rule
    return payment
  }
}
