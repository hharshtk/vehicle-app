import Foundation
import Observation
import VehicleCore

/// A service or any other cost while it is typed.
@MainActor @Observable
final class ExpenseDraft {
  /// One job that a service can include.
  struct Job: Hashable, Identifiable {
    let item: ServiceItem
    /// Empty for the jobs the app knows.
    let customName: String
    var id: String { "\(item.rawValue)-\(customName)" }
    var name: String { item == .custom && !customName.isEmpty ? customName : item.name }
  }

  let vehicle: VehicleSnapshot
  let isService: Bool
  let odometer: OdometerInput
  let photo: PhotoInput
  var amount = ""
  var currency: Currency
  var category: ExpenseCategory
  var title = ""
  var vendor = ""
  var date: Date { didSet { odometer.moment = moment } }
  var warrantyEnds: CalendarDate?
  var note = ""
  private(set) var jobs: [Job]
  private(set) var chosen: Set<Job> = []

  private let original: Expense?
  private let originalItems: [ServiceRecordItem]
  private let context: AppContext
  private let format: Format

  /// - Parameter plan: The planned service this one completes. Its job starts chosen.
  init(
    _ vehicle: VehicleSnapshot, isService: Bool, completing plan: ServicePlan? = nil, editing item: LogItem? = nil,
    photo: PhotoInput = PhotoInput(), context: AppContext, format: Format
  ) {
    self.vehicle = vehicle
    self.isService = isService
    self.photo = photo
    self.context = context
    self.format = format
    if case .expense(let expense, let items)? = item { (original, originalItems) = (expense, items) } else { (original, originalItems) = (nil, []) }

    currency = original?.amount.currency ?? vehicle.vehicle.currency
    category = original?.category ?? (isService ? .service : .repair)
    date = original?.moment.date ?? context.now()
    odometer = OdometerInput(
      vehicle, reading: original?.odometer, moment: original?.moment ?? context.moment, replacing: original?.id, isRequired: false,
      format: format)

    let known = ServiceItem.allCases.filter { $0 != .custom && ($0 != .chain || vehicle.vehicle.bodyType.isTwoWheeler) }
      .map { Job(item: $0, customName: "") }
    let custom = (vehicle.analysis.history.servicePlans.map { ($0.item, $0.customName) } + originalItems.map { ($0.item, $0.customName) })
      .filter { !$0.1.isEmpty || !known.map(\.item).contains($0.0) }
      .map { Job(item: $0.0, customName: $0.1) }
    jobs = known + custom.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }

    if let original {
      amount = format.editable(original.amount.amount, currency.minorDigits)
      (title, vendor, note, warrantyEnds) = (original.title, original.vendor, original.note, original.warrantyEnds)
      chosen = Set(originalItems.map { Job(item: $0.item, customName: $0.customName) })
    } else if let plan {
      chosen = [Job(item: plan.item, customName: plan.customName)]
    }
  }

  // MARK: Jobs

  func toggle(_ job: Job) {
    if chosen.remove(job) == nil { chosen.insert(job) }
  }

  func addJob(named name: String) {
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { return }
    let job = Job(item: .custom, customName: name)
    if !jobs.contains(job) { jobs.append(job) }
    chosen.insert(job)
  }

  private func plan(for job: Job) -> ServicePlan? {
    vehicle.analysis.history.servicePlans.first(completedBy: job.item, named: job.customName)
  }

  /// Plans that start again when this is saved.
  var completedPlans: [ServicePlan] { jobs.filter(chosen.contains).compactMap(plan) }

  // MARK: Result

  var isEditing: Bool { original != nil }
  var moment: Moment { original.map { Moment(date: date, timeZoneID: $0.moment.timeZoneID) } ?? context.moment(at: date) }

  /// A free service is fine, but something must say what it was.
  var isReady: Bool {
    guard odometer.isReady else { return false }
    let paid = format.decimal(from: amount)
    return isService ? !chosen.isEmpty && (paid != nil || amount.trimmingCharacters(in: .whitespaces).isEmpty) : (paid ?? 0) > 0
  }

  /// The expense, its jobs, and a record of a new odometer if there is one. Jobs that were taken off are marked deleted.
  func records() -> [any VehicleRecord] {
    guard isReady else { return [] }
    func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    let paid = Money(format.decimal(from: amount) ?? 0, currency)
    var expense = original ?? Expense(vehicleID: vehicle.id, moment: moment, category: category, title: "", amount: paid)
    expense.moment = moment
    expense.category = isService ? .service : category
    (expense.title, expense.vendor, expense.note) = (trimmed(title), trimmed(vendor), trimmed(note))
    expense.amount = paid
    expense.odometer = odometer.distance
    expense.warrantyEnds = warrantyEnds

    let old = Dictionary(originalItems.map { (Job(item: $0.item, customName: $0.customName), $0) }, uniquingKeysWith: { first, _ in first })
    let items = jobs.filter(chosen.contains).map { job -> ServiceRecordItem in
      var item = old[job] ?? ServiceRecordItem(expenseID: expense.id, item: job.item, customName: job.customName)
      item.planID = item.planID ?? plan(for: job)?.id
      return item
    }
    let removed = old.filter { !chosen.contains($0.key) }.values.map { item -> ServiceRecordItem in
      var item = item
      item.stamp.deletedAt = context.now()
      return item
    }
    return [expense] + items + removed + (odometer.replacement(for: vehicle.id).map { [$0] } ?? [])
  }
}
