import Foundation

public enum ServiceItem: String, Codable, CaseIterable, Sendable {
  case oil, tyres, brakes, chain, custom
}

/// One job finished during a service. A service is an `Expense` with one or more of these.
public struct ServiceRecordItem: VehicleRecord {
  public var id: UUID
  public var expenseID: UUID
  /// The plan this job completes, if there is one.
  public var planID: UUID?
  public var item: ServiceItem
  public var customName: String
  public var stamp: Stamp

  public init(
    id: UUID = UUID(), expenseID: UUID, planID: UUID? = nil, item: ServiceItem, customName: String = "",
    stamp: Stamp = .unsaved
  ) {
    self.id = id
    self.expenseID = expenseID
    self.planID = planID
    self.item = item
    self.customName = customName
    self.stamp = stamp
  }
}

/// "Oil every 10,000 km or 12 months, whichever comes first."
public struct ServicePlan: VehicleRecord {
  public var id: UUID
  public var vehicleID: UUID
  public var item: ServiceItem
  public var customName: String
  public var everyDistance: Distance?
  public var everyMonths: Int?
  /// When it was last done before the app knew about it. Later services replace this.
  public var startedOn: CalendarDate
  public var startedAt: Distance
  public var stamp: Stamp

  public init(
    id: UUID = UUID(), vehicleID: UUID, item: ServiceItem, customName: String = "", everyDistance: Distance? = nil,
    everyMonths: Int? = nil, startedOn: CalendarDate, startedAt: Distance, stamp: Stamp = .unsaved
  ) {
    self.id = id
    self.vehicleID = vehicleID
    self.item = item
    self.customName = customName
    self.everyDistance = everyDistance
    self.everyMonths = everyMonths
    self.startedOn = startedOn
    self.startedAt = startedAt
    self.stamp = stamp
  }
}

public enum DocumentType: String, Codable, CaseIterable, Sendable {
  case insurance, registration, licence, roadTax, inspection, other
}

public struct VehicleDocument: VehicleRecord {
  public var id: UUID
  public var vehicleID: UUID
  public var type: DocumentType
  public var title: String
  public var provider: String
  /// Private. Masked on screen, and never sent to notifications, widgets or logs.
  public var number: String
  public var startsOn: CalendarDate?
  public var expiresOn: CalendarDate?
  public var premium: Money?
  public var reminderDays: [Int]
  public var note: String
  public var stamp: Stamp

  public init(
    id: UUID = UUID(), vehicleID: UUID, type: DocumentType, title: String = "", provider: String = "",
    number: String = "", startsOn: CalendarDate? = nil, expiresOn: CalendarDate? = nil, premium: Money? = nil,
    reminderDays: [Int] = [30, 7, 1], note: String = "", stamp: Stamp = .unsaved
  ) {
    self.id = id
    self.vehicleID = vehicleID
    self.type = type
    self.title = title
    self.provider = provider
    self.number = number
    self.startsOn = startsOn
    self.expiresOn = expiresOn
    self.premium = premium
    self.reminderDays = reminderDays
    self.note = note
    self.stamp = stamp
  }
}

public struct RecurringPayment: VehicleRecord {
  public var id: UUID
  public var vehicleID: UUID?
  public var payee: String
  public var purpose: String
  public var category: ExpenseCategory
  public var amount: Money
  public var rule: RecurrenceRule
  public var isActive: Bool
  public var stamp: Stamp

  public init(
    id: UUID = UUID(), vehicleID: UUID? = nil, payee: String, purpose: String = "", category: ExpenseCategory,
    amount: Money, rule: RecurrenceRule, isActive: Bool = true, stamp: Stamp = .unsaved
  ) {
    self.id = id
    self.vehicleID = vehicleID
    self.payee = payee
    self.purpose = purpose
    self.category = category
    self.amount = amount
    self.rule = rule
    self.isActive = isActive
    self.stamp = stamp
  }
}

public enum PaymentStatus: String, Codable, CaseIterable, Sendable { case due, paid, skipped }

/// One period of a recurring payment.
public struct PaymentRecord: VehicleRecord {
  public let id: UUID
  public let recurringPaymentID: UUID
  /// `2027-02`, or the due date for weekly payments.
  public let period: String
  public var dueOn: CalendarDate
  public var amount: Money
  public var paidOn: CalendarDate?
  public var status: PaymentStatus
  /// The expense made when it was paid.
  public var expenseID: UUID?
  public var stamp: Stamp

  public init(
    recurringPaymentID: UUID, period: String, dueOn: CalendarDate, amount: Money, paidOn: CalendarDate? = nil,
    status: PaymentStatus = .due, expenseID: UUID? = nil, stamp: Stamp = .unsaved
  ) {
    self.id = Self.id(for: recurringPaymentID, period: period)
    self.recurringPaymentID = recurringPaymentID
    self.period = period
    self.dueOn = dueOn
    self.amount = amount
    self.paidOn = paidOn
    self.status = status
    self.expenseID = expenseID
    self.stamp = stamp
  }

  /// The same payment and period always give the same ID, so two offline phones make one record.
  public static func id(for recurringPaymentID: UUID, period: String) -> UUID {
    UUID(namespace: recurringPaymentID, name: period)
  }
}

public enum AttachmentOwner: String, Codable, CaseIterable, Sendable {
  case vehicle, energyEntry, expense, document
}

/// Describes a photo or PDF. The file itself is stored apart, so lists stay fast.
public struct Attachment: VehicleRecord {
  public var id: UUID
  public var ownerType: AttachmentOwner
  public var ownerID: UUID
  public var fileName: String
  public var contentType: String
  public var byteCount: Int
  public var stamp: Stamp

  public init(
    id: UUID = UUID(), ownerType: AttachmentOwner, ownerID: UUID, fileName: String, contentType: String,
    byteCount: Int, stamp: Stamp = .unsaved
  ) {
    self.id = id
    self.ownerType = ownerType
    self.ownerID = ownerID
    self.fileName = fileName
    self.contentType = contentType
    self.byteCount = byteCount
    self.stamp = stamp
  }
}
