import Foundation

public struct ReminderSettings: Hashable, Codable, Sendable {
  public var documents: Bool
  public var services: Bool
  public var payments: Bool

  public init(documents: Bool = true, services: Bool = true, payments: Bool = true) {
    self.documents = documents
    self.services = services
    self.payments = payments
  }
}

/// One notification to queue, on `day` at 9:00 wherever the phone is.
public struct PlannedReminder: Identifiable, Hashable, Sendable {
  public enum Subject: Hashable, Sendable {
    case service(ServicePlan)
    case document(VehicleDocument)
    case payment(RecurringPayment, PaymentPeriod)
  }

  /// Stays the same when the plan is made again, so a notification is replaced and not doubled.
  public let id: String
  public let subject: Subject
  public let vehicleID: UUID?
  public let dueOn: CalendarDate
  public let day: CalendarDate

  public var daysBefore: Int { dueOn.days(since: day) }
}

public enum ReminderPlanner {
  public static let hour = 9
  static let serviceDays = [14, 3]
  /// Far enough ahead to fill the queue even with one weekly payment.
  private static let horizon = 400

  /// The nearest reminders. iOS keeps only a limited number, so refill the queue after every change.
  public static func plan(
    due: [DueItem], payments: [RecurringPayment], records: [PaymentRecord], now: Moment,
    settings: ReminderSettings = ReminderSettings(), limit: Int = 50
  ) -> [PlannedReminder] {
    let today = now.localDate
    let secondsToday = now.date.timeIntervalSince(today.start(in: now.timeZone))
    let first = secondsToday < Double(hour) * 3600 ? today : today.adding(days: 1)
    var reminders: [PlannedReminder] = []

    func add(_ kind: String, _ subject: PlannedReminder.Subject, vehicle: UUID?, dueOn: CalendarDate, daysBefore: Int) {
      let day = dueOn.adding(days: -daysBefore)
      guard day >= first else { return }
      reminders.append(
        PlannedReminder(id: "\(kind)-\(dueOn)-\(daysBefore)", subject: subject, vehicleID: vehicle, dueOn: dueOn, day: day))
    }

    for item in due {
      guard let dueOn = item.dueOn else { continue }
      switch item.subject {
      case .document(let document) where settings.documents:
        for days in Set(document.reminderDays) {
          add("document-\(document.id)", .document(document), vehicle: item.vehicleID, dueOn: dueOn, daysBefore: days)
        }
      case .service(let plan, _) where settings.services:
        for days in serviceDays {
          add("service-\(plan.id)", .service(plan), vehicle: item.vehicleID, dueOn: dueOn, daysBefore: days)
        }
      default: break
      }
    }
    if settings.payments {
      for payment in payments where !payment.isDeleted {
        for period in payment.openPeriods(records, through: today.adding(days: horizon)) {
          add("payment-\(payment.id)", .payment(payment, period), vehicle: payment.vehicleID, dueOn: period.dueOn, daysBefore: 0)
        }
      }
    }
    return Array(reminders.sorted { ($0.day, $0.id) < ($1.day, $1.id) }.prefix(limit))
  }
}
