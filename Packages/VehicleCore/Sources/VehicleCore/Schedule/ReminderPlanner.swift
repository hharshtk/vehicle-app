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
  /// What has to be settled before it stops mattering. See `ReminderPlanner.openTopics`.
  public let topic: String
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

    func add(_ topic: String, _ subject: PlannedReminder.Subject, vehicle: UUID?, dueOn: CalendarDate, daysBefore: Int) {
      let day = dueOn.adding(days: -daysBefore)
      guard day >= first else { return }
      reminders.append(
        PlannedReminder(
          id: "\(topic)-\(dueOn)-\(daysBefore)", topic: topic, subject: subject, vehicleID: vehicle, dueOn: dueOn, day: day))
    }

    for item in due {
      guard let dueOn = item.dueOn else { continue }
      switch item.subject {
      case .document(let document) where settings.documents:
        for days in Set(document.reminderDays) {
          add(topic(item), .document(document), vehicle: item.vehicleID, dueOn: dueOn, daysBefore: days)
        }
      case .service(let plan, _) where settings.services:
        for days in serviceDays {
          add(topic(item), .service(plan), vehicle: item.vehicleID, dueOn: dueOn, daysBefore: days)
        }
      default: break
      }
    }
    if settings.payments {
      for payment in payments where !payment.isDeleted {
        for period in payment.openPeriods(records, through: today.adding(days: horizon)) {
          add(topic(payment, period), .payment(payment, period), vehicle: payment.vehicleID, dueOn: period.dueOn, daysBefore: 0)
        }
      }
    }
    return Array(reminders.sorted { ($0.day, $0.id) < ($1.day, $1.id) }.prefix(limit))
  }

  /// Everything a reminder may still be about: this end date of a document, this round of a service, this period of a payment.
  ///
  /// A reminder that was put off, or that is still on the lock screen, is out of date once its topic is not in here.
  public static func openTopics(
    due: [DueItem], payments: [RecurringPayment], records: [PaymentRecord], today: CalendarDate
  ) -> Set<String> {
    // Due lists one period per payment, and an older one may be unpaid as well.
    let periods = payments.filter { !$0.isDeleted }.flatMap { payment in
      payment.openPeriods(records, through: today).map { topic(payment, $0) }
    }
    return Set(due.map(topic) + periods)
  }

  private static func topic(_ item: DueItem) -> String {
    switch item.subject {
    // The estimated date moves with every reading, the last service does not.
    case .service(let plan, let forecast): "service-\(plan.id)-\(forecast.lastDoneOn)"
    case .document(let document): "document-\(document.id)-\(document.expiresOn?.description ?? "")"
    case .payment(let payment, let period): topic(payment, period)
    }
  }

  private static func topic(_ payment: RecurringPayment, _ period: PaymentPeriod) -> String { "payment-\(payment.id)-\(period.name)" }
}
