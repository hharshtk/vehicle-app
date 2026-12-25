import Foundation
import VehicleCore

/// One notification in plain words, before iOS gets it.
struct ReminderRequest: Hashable, Sendable {
  enum Action: String, Sendable { case payment, service, document
    /// An instalment that the bank takes by itself, so there is nothing to mark as paid.
    case loan
  }

  let id: String
  /// Once this is settled the reminder is out of date. See `ReminderPlanner.openTopics`.
  let topic: String
  let title: String
  let body: String
  let day: CalendarDate
  let action: Action
  /// The document, plan, payment or loan it is about.
  let subjectID: UUID
  /// The period of a payment or an instalment.
  var period: String?
}

extension ReminderRequest {
  /// Never holds a document number: a notification can be read on a locked phone.
  init(_ reminder: PlannedReminder, vehicle: String?, format: Format) {
    id = reminder.id
    topic = reminder.topic
    day = reminder.day
    let days = reminder.daysBefore
    let date = format.fullDay(reminder.dueOn)
    switch reminder.subject {
    case .document(let document):
      action = .document
      subjectID = document.id
      title =
        switch days {
        case 0: String(localized: "\(document.name) ends today")
        case 1: String(localized: "\(document.name) ends tomorrow")
        default: String(localized: "\(document.name) ends in \(days) days")
        }
      body = [vehicle, date].compactMap(\.self).joined(separator: " · ")
    case .service(let plan):
      action = .service
      subjectID = plan.id
      title = String(localized: "\(plan.name) is due in about \(days) days")
      body = [vehicle, String(localized: "\(date), estimated")].compactMap(\.self).joined(separator: " · ")
    case .payment(let payment, let period):
      action = .payment
      subjectID = payment.id
      self.period = period.name
      title = String(localized: "\(payment.payee): \(format.money(period.amount)) is due today")
      body = [payment.purpose.isEmpty ? nil : payment.purpose, vehicle].compactMap(\.self).joined(separator: " · ")
    case .loan(let loan, let line):
      action = loan.isAutomatic ? .loan : .payment
      subjectID = loan.id
      period = line.period
      let amount = format.money(line.payment)
      title =
        loan.isAutomatic
        ? String(localized: "\(loan.name): \(amount) leaves your account in \(days) days")
        : String(localized: "\(loan.name): \(amount) is due today")
      body = [vehicle, loan.isAutomatic ? date : nil].compactMap(\.self).joined(separator: " · ")
    }
  }
}
