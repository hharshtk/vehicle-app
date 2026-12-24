import DesignSystem
import LocalAuthentication
import SwiftUI
import VehicleCore

/// One document, service plan or recurring payment with everything known about it.
struct UpkeepDetailView: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var form: UpkeepForm?
  let upkeep: Upkeep

  var body: some View {
    ScrollView {
      VStack(spacing: Spacing.m) { content }
        .padding(Spacing.m)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
    }
    .background(Palette.background.color)
    .navigationTitle(title)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Menu("Actions", systemImage: "ellipsis") {
          Button("Edit", systemImage: "pencil") { edit() }
          Button("Delete", systemImage: "trash", role: .destructive) { Task { await delete() } }
        }
      }
    }
    .upkeepForms($form)
  }

  private var due: DueItem? { model.garage.due.first { $0.upkeep == upkeep } }

  private var title: String {
    switch upkeep {
    case .document(let id): model.document(id)?.name ?? ""
    case .plan(let id): model.plan(id)?.name ?? ""
    case .payment(let id): model.payment(id)?.payee ?? ""
    }
  }

  @ViewBuilder private var content: some View {
    switch upkeep {
    case .document(let id): if let document = model.document(id) { DocumentDetail(document: document, due: due, form: $form) }
    case .plan(let id): if let plan = model.plan(id) { PlanDetail(plan: plan, due: due, form: $form) }
    case .payment(let id): if let payment = model.payment(id) { PaymentDetail(payment: payment, due: due, form: $form) }
    }
  }

  private func edit() {
    switch upkeep {
    case .document(let id): form = model.document(id).map { .editDocument($0) }
    case .plan(let id): form = model.plan(id).map { .editPlan($0) }
    case .payment(let id): form = model.payment(id).map { .editPayment($0) }
    }
  }

  private func delete() async {
    dismiss()
    switch upkeep {
    case .document(let id):
      if let document = model.document(id) { await model.delete([document], notice: String(localized: "\(document.name) deleted")) }
    case .plan(let id): if let plan = model.plan(id) { await model.delete([plan], notice: String(localized: "Service plan deleted")) }
    case .payment(let id): if let payment = model.payment(id) { await model.delete(payment) }
    }
  }
}

/// The big line at the top of each detail: what it is and when it is due.
private struct DetailHeader<Mark: View>: View {
  let title: String
  let detail: String
  var isOverdue = false
  @ViewBuilder let mark: Mark

  var body: some View {
    VStack(spacing: Spacing.xs) {
      mark
      Text(title).font(.title2.bold()).multilineTextAlignment(.center)
      Text(detail)
        .font(.subheadline.weight(isOverdue ? .semibold : .regular))
        .foregroundStyle(isOverdue ? Palette.overdue.color : Palette.secondaryText.color)
        .multilineTextAlignment(.center)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, Spacing.xs)
    .accessibilityElement(children: .combine)
  }
}

struct FactsCard: View {
  let facts: [EntryDetailView.Fact]

  var body: some View {
    Card {
      VStack(spacing: Spacing.s) {
        ForEach(Array(facts.enumerated()), id: \.offset) { index, fact in
          if index > 0 { Hairline() }
          FactRow(fact: fact)
        }
      }
    }
  }
}

// MARK: Documents

private struct DocumentDetail: View {
  @Environment(GarageModel.self) private var model
  /// Documents stay locked until Face ID or the passcode opens them, if the owner chose that.
  @State private var isUnlocked = false
  @State private var showsNumber = false
  let document: VehicleDocument
  let due: DueItem?
  @Binding var form: UpkeepForm?

  var body: some View {
    let isLocked = model.preferences.lockDocuments && !isUnlocked
    DetailHeader(
      title: document.name, detail: due.map { DueText($0, model).when } ?? String(localized: "No end date"), isOverdue: due?.urgency == .overdue
    ) {
      CategoryBadge(.expense(document.type.expenseCategory))
    }
    Button("Renewed") { form = .renew(document) }.buttonStyle(.primary)
    FactsCard(
      facts: [
        EntryDetailView.Fact(String(localized: "Vehicle"), model.vehicle(document.vehicleID)?.vehicle.name),
        EntryDetailView.Fact(document.type == .insurance ? String(localized: "Insurer") : String(localized: "Issued by"), document.provider),
        EntryDetailView.Fact(String(localized: "Starts on"), document.startsOn.map(model.format.fullDay)),
        EntryDetailView.Fact(String(localized: "Ends on"), document.expiresOn.map(model.format.fullDay)),
        EntryDetailView.Fact(String(localized: "Yearly cost"), document.premium.map(model.format.money)),
        EntryDetailView.Fact(String(localized: "Note"), document.note),
      ].compactMap(\.self))
    if isLocked {
      Card {
        VStack(spacing: Spacing.s) {
          Label("Number and photo are locked", systemImage: "lock.fill").font(.headline)
          Button("Unlock") { Task { isUnlocked = await DocumentLock.open() } }.buttonStyle(.rowAction)
        }
        .frame(maxWidth: .infinity)
      }
    } else {
      if !document.number.isEmpty { number }
      ForEach(model.attachments(of: document.id)) { AttachmentView(attachment: $0) }
    }
  }

  private var number: some View {
    Card {
      HStack {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
          Text("Number").font(.footnote).foregroundStyle(Palette.secondaryText.color)
          Text(showsNumber ? document.number : document.maskedNumber)
            .font(.body.weight(.medium).monospaced())
            .textSelection(.enabled)
            .accessibilityLabel(showsNumber ? document.number : String(localized: "Hidden number"))
        }
        Spacer()
        Button(showsNumber ? "Hide number" : "Show number", systemImage: showsNumber ? "eye.slash" : "eye") { showsNumber.toggle() }
          .labelStyle(.iconOnly)
          .buttonStyle(.quiet)
        if showsNumber {
          Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = document.number }
            .labelStyle(.iconOnly)
            .buttonStyle(.quiet)
        }
      }
    }
    .privacySensitive()
  }
}

extension VehicleDocument {
  /// Only the last two characters, so the owner recognises it and nobody else can use it.
  var maskedNumber: String {
    let characters = number.filter { !$0.isWhitespace }
    return String(repeating: "•", count: 8) + (characters.count > 5 ? String(characters.suffix(2)) : "")
  }
}

enum DocumentLock {
  /// Face ID, Touch ID or the passcode.
  static func open() async -> Bool {
    let context = LAContext()
    // Without a passcode there is nothing to unlock with, so nothing is kept from the owner either.
    guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return true }
    return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: String(localized: "Open your documents"))) ?? false
  }
}

// MARK: Service plans

private struct PlanDetail: View {
  @Environment(GarageModel.self) private var model
  let plan: ServicePlan
  let due: DueItem?
  @Binding var form: UpkeepForm?

  var body: some View {
    let vehicle = model.vehicle(plan.vehicleID)
    let unit = vehicle?.vehicle.distanceUnit ?? .kilometers
    if let due, case .service(_, let forecast) = due.subject {
      DetailHeader(title: plan.name, detail: DueText(due, model).when, isOverdue: due.urgency == .overdue) {
        ServiceRing(symbol: plan.item.symbol, left: 1 - forecast.progress, isOverdue: forecast.isOverdue).scaleEffect(1.5).padding(Spacing.m)
      }
      Button("Done") { form = .done(plan) }.buttonStyle(.primary)
      FactsCard(
        facts: [
          EntryDetailView.Fact(String(localized: "Vehicle"), vehicle?.vehicle.name),
          EntryDetailView.Fact(String(localized: "Every"), every(unit)),
          EntryDetailView.Fact(String(localized: "Last done"), model.format.fullDay(forecast.lastDoneOn)),
          EntryDetailView.Fact(String(localized: "Due at"), forecast.dueReading.map { model.format.distance($0.kilometers, in: unit) }),
          EntryDetailView.Fact(String(localized: "Due by date"), forecast.dueByTime.map(model.format.fullDay)),
          EntryDetailView.Fact(
            String(localized: "Your usual distance"),
            forecast.dailyDistance.map { String(localized: "\(model.format.distance($0.kilometersPerDay, in: unit)) a day") }),
        ].compactMap(\.self))
      if forecast.isEstimated {
        Text("The date is estimated from how far you drive.").font(.footnote).foregroundStyle(Palette.secondaryText.color)
      } else if forecast.dueDate == nil {
        Text("Add odometer readings at least 14 days apart to see an estimated date.").font(.footnote).foregroundStyle(Palette.secondaryText.color)
      }
      history
    }
  }

  private func every(_ unit: DistanceUnit) -> String {
    [plan.everyDistance.map { model.format.distance($0) }, plan.everyMonths.map { String(localized: "\($0) months") }]
      .compactMap(\.self).formatted(.list(type: .or))
  }

  @ViewBuilder private var history: some View {
    let done = model.vehicle(plan.vehicleID)?.log.filter { item in
      if case .expense(_, let jobs) = item { jobs.contains { $0.planID == plan.id } } else { false }
    }
    if let done, !done.isEmpty { HistoryCard(items: done) }
  }
}

private struct HistoryCard: View {
  private enum Sheet: Identifiable {
    case detail(LogItem), edit(LogItem)

    var id: String {
      switch self {
      case .detail(let item): "detail-\(item.id)"
      case .edit(let item): "edit-\(item.id)"
      }
    }
  }

  @State private var sheet: Sheet?
  let items: [LogItem]

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.xs) {
      Text("History").font(.title3.bold()).accessibilityAddTraits(.isHeader)
      Card {
        VStack(spacing: Spacing.s) {
          ForEach(items) { item in
            if item.id != items.first?.id { Hairline() }
            Button { sheet = .detail(item) } label: { LogRow(item: item) }.buttonStyle(.plain)
          }
        }
      }
    }
    .sheet(item: $sheet) { opened in
      switch opened {
      case .detail(let item): EntryDetailView(item: item) { sheet = .edit(item) }
      case .edit(let item): EditSheet(item: item)
      }
    }
  }
}

// MARK: Recurring payments

private struct PaymentDetail: View {
  @Environment(GarageModel.self) private var model
  let payment: RecurringPayment
  let due: DueItem?
  @Binding var form: UpkeepForm?

  var body: some View {
    let records = model.records(of: payment)
    DetailHeader(
      title: payment.payee, detail: due.map { DueText($0, model).when } ?? String(localized: "Stopped"), isOverdue: due?.urgency == .overdue
    ) { CategoryBadge(model.style(.expense(payment.category))) }
    if case .payment(_, let period)? = due?.subject {
      Button("Paid") { Task { await model.pay(payment, period) } }.buttonStyle(.primary)
      HStack(spacing: Spacing.s) {
        Button("Change amount") { form = .changeAmount(payment, period) }.buttonStyle(.rowAction)
        Button("Skip this time") { Task { await model.skip(payment, period) } }.buttonStyle(.rowAction)
      }
    }
    FactsCard(
      facts: [
        EntryDetailView.Fact(String(localized: "What for"), payment.purpose),
        EntryDetailView.Fact(String(localized: "Vehicle"), model.vehicle(payment.vehicleID)?.vehicle.name),
        EntryDetailView.Fact(String(localized: "Amount"), model.format.money(payment.amount)),
        EntryDetailView.Fact(String(localized: "How often"), payment.rule.frequency.name),
        EntryDetailView.Fact(String(localized: "Next due on"), due?.dueOn.map(model.format.fullDay)),
      ].compactMap(\.self))
    Button(payment.isActive ? "Stop this payment" : "Start it again") { Task { await toggle() } }
      .font(.subheadline)
      .buttonStyle(.quiet)
    let settled = records.filter { $0.status != .due }
    if !settled.isEmpty {
      VStack(alignment: .leading, spacing: Spacing.xs) {
        Text("History").font(.title3.bold()).accessibilityAddTraits(.isHeader)
        FactsCard(facts: settled.compactMap { EntryDetailView.Fact(model.format.fullDay($0.dueOn), state($0)) })
      }
    }
  }

  private func state(_ record: PaymentRecord) -> String {
    guard record.status == .paid else { return String(localized: "Skipped") }
    // The expense may have been corrected later.
    let expense = model.contents.histories.lazy.flatMap(\.expenses).first { $0.id == record.expenseID }
    return model.format.money(expense?.amount ?? record.amount)
  }

  private func toggle() async {
    var changed = payment.isActive ? payment : payment.resumed(on: model.context.today)
    if payment.isActive { changed.isActive = false }
    await model.save(
      [changed], notice: changed.isActive ? String(localized: "\(payment.payee) is back in Due") : String(localized: "\(payment.payee) stopped"),
      undo: { await model.save([payment]) })
  }
}
