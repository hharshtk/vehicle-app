import DesignSystem
import Foundation
import SwiftUI
import VehicleCore

/// A document, service plan, recurring payment or loan, looked up fresh each time so an edit shows at once.
enum Upkeep: Hashable {
  case document(UUID)
  case plan(UUID)
  case payment(UUID)
  case loan(UUID)
  /// Every instalment of a loan.
  case loanSchedule(UUID)
}

extension DueItem {
  var upkeep: Upkeep {
    switch subject {
    case .service(let plan, _): .plan(plan.id)
    case .document(let document): .document(document.id)
    case .payment(let payment, _): .payment(payment.id)
    case .loan(let report, _): .loan(report.id)
    }
  }

  /// The bank takes the money, so there is nothing to do.
  var happensByItself: Bool { if case .loan(let report, _) = subject { report.loan.isAutomatic } else { false } }
}

extension GarageModel {
  func document(_ id: UUID) -> VehicleDocument? { contents.documents.first { $0.id == id } }
  func payment(_ id: UUID) -> RecurringPayment? { contents.payments.first { $0.id == id } }
  func plan(_ id: UUID) -> ServicePlan? { contents.histories.lazy.flatMap(\.servicePlans).first { $0.id == id } }

  /// Newest first.
  func records(of payment: RecurringPayment) -> [PaymentRecord] {
    contents.paymentRecords.filter { $0.recurringPaymentID == payment.id }.sorted { $0.dueOn > $1.dueOn }
  }

  // MARK: The one action on each row

  /// Creates the expense and moves on to the next due date.
  func pay(_ payment: RecurringPayment, _ period: PaymentPeriod, closing sheet: DismissAction? = nil) async {
    let settled = payment.pay(period, at: context.moment)
    let added: [any VehicleRecord] = [settled.record] + (settled.expense.map { [$0] } ?? [])
    await settle(payment, period, with: added, saying: String(localized: "\(payment.payee) paid"), closing: sheet)
  }

  func skip(_ payment: RecurringPayment, _ period: PaymentPeriod) async {
    await settle(payment, period, with: [payment.skip(period)], saying: String(localized: "Skipped this time"))
  }

  private func settle(
    _ payment: RecurringPayment, _ period: PaymentPeriod, with added: [any VehicleRecord], saying text: String, closing sheet: DismissAction? = nil
  ) async {
    // The record of a period whose amount was changed before.
    let earlier = contents.paymentRecords.filter { $0.recurringPaymentID == payment.id && $0.period == period.name }
    await save(added, notice: text, haptic: .success, undo: { await self.takeBack(added, restoring: earlier) }, closing: sheet)
  }

  /// Also hides the periods that were never paid. Expenses that were made stay in the log.
  func delete(_ payment: RecurringPayment) async {
    await delete([payment], notice: String(localized: "Payment deleted"))
  }
}
