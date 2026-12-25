import Foundation

/// A service, document, payment or loan instalment that will need the owner, with one clear action.
public struct DueItem: Identifiable, Hashable, Sendable {
  public enum Subject: Hashable, Sendable {
    case service(ServicePlan, ServiceForecast)
    case document(VehicleDocument)
    case payment(RecurringPayment, PaymentPeriod)
    case loan(LoanReport, LoanReport.Line)
  }

  public enum Urgency: Int, CaseIterable, Comparable, Sendable {
    case overdue, week, month, later

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
  }

  public let subject: Subject
  /// `nil` for a payment that belongs to no single vehicle.
  public let vehicleID: UUID?
  /// `nil` when a service is due by distance and the daily distance is still unknown.
  public let dueOn: CalendarDate?
  public let daysLeft: Int?
  public let isEstimated: Bool
  public let urgency: Urgency

  public var id: UUID {
    switch subject {
    case .service(let plan, _): plan.id
    case .document(let document): document.id
    case .payment(let payment, _): payment.id
    case .loan(let report, _): report.id
    }
  }

  private init(
    _ subject: Subject, vehicleID: UUID?, dueOn: CalendarDate?, isEstimated: Bool = false, isOverdue: Bool = false,
    today: CalendarDate
  ) {
    self.subject = subject
    self.vehicleID = vehicleID
    self.dueOn = dueOn
    self.isEstimated = isEstimated
    daysLeft = dueOn?.days(since: today)
    urgency =
      switch daysLeft {
      case _ where isOverdue: .overdue
      case .some(..<0): .overdue
      case .some(...7): .week
      case .some(...30): .month
      default: .later
      }
  }

  /// Everything due for the given vehicles, most urgent first.
  ///
  /// - Parameter analyses: Vehicles in use. Leave archived ones out, and theirs disappear too.
  public static func list(
    _ analyses: [VehicleAnalysis], documents: [VehicleDocument], payments: [RecurringPayment], records: [PaymentRecord],
    loans: [LoanReport] = [], today: CalendarDate
  ) -> [DueItem] {
    let vehicles = Set(analyses.map(\.history.vehicle.id))
    var items: [DueItem] = []
    for analysis in analyses {
      for plan in analysis.history.servicePlans where !plan.isDeleted {
        let forecast = analysis.forecast(for: plan, today: today)
        items.append(
          DueItem(
            .service(plan, forecast), vehicleID: plan.vehicleID, dueOn: forecast.dueDate,
            isEstimated: forecast.isEstimated, isOverdue: forecast.isOverdue, today: today))
      }
    }
    for document in documents where !document.isDeleted && vehicles.contains(document.vehicleID) {
      guard let expires = document.expiresOn else { continue }
      items.append(DueItem(.document(document), vehicleID: document.vehicleID, dueOn: expires, today: today))
    }
    for payment in payments where !payment.isDeleted {
      if let vehicle = payment.vehicleID, !vehicles.contains(vehicle) { continue }
      guard let period = payment.nextOpenPeriod(records) else { continue }
      items.append(DueItem(.payment(payment, period), vehicleID: payment.vehicleID, dueOn: period.dueOn, today: today))
    }
    for report in loans where vehicles.contains(report.loan.vehicleID) {
      guard let line = report.next else { continue }
      items.append(DueItem(.loan(report, line), vehicleID: report.loan.vehicleID, dueOn: line.dueOn, today: today))
    }
    return items.sorted { a, b in
      if a.urgency != b.urgency { return a.urgency < b.urgency }
      return switch (a.dueOn, b.dueOn) {
      case (let x?, let y?) where x != y: x < y
      case (.some, nil): true
      case (nil, .some): false
      default: a.id.uuidString < b.id.uuidString
      }
    }
  }
}
