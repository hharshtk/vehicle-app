import DesignSystem
import SwiftUI
import VehicleCore

/// The sheets that add and change what comes due.
enum UpkeepForm: Identifiable {
  case newDocument(Vehicle, DocumentType)
  case editDocument(VehicleDocument)
  case renew(VehicleDocument)
  case newPlan(Vehicle)
  case editPlan(ServicePlan)
  case done(ServicePlan)
  case newPayment(Vehicle)
  case editPayment(RecurringPayment)
  case changeAmount(RecurringPayment, PaymentPeriod)
  case newLoan(Vehicle, replacing: RecurringPayment? = nil)
  case editLoan(LoanReport)
  case payExtra(LoanReport, amount: Money? = nil, isPayoff: Bool = false)
  case editExtra(LoanReport, LoanEntry)
  case matchBalance(LoanReport, LoanEntry? = nil)

  var id: String {
    switch self {
    case .newDocument: "newDocument"
    case .editDocument(let document): "editDocument-\(document.id)"
    case .renew(let document): "renew-\(document.id)"
    case .newPlan: "newPlan"
    case .editPlan(let plan): "editPlan-\(plan.id)"
    case .done(let plan): "done-\(plan.id)"
    case .newPayment: "newPayment"
    case .editPayment(let payment): "editPayment-\(payment.id)"
    case .changeAmount(let payment, _): "changeAmount-\(payment.id)"
    case .newLoan: "newLoan"
    case .editLoan(let report): "editLoan-\(report.id)"
    case .payExtra(let report, _, _): "payExtra-\(report.id)"
    case .editExtra(_, let entry): "editExtra-\(entry.id)"
    case .matchBalance(let report, _): "matchBalance-\(report.id)"
    }
  }
}

extension View {
  func upkeepForms(_ form: Binding<UpkeepForm?>) -> some View {
    sheet(item: form) { UpkeepFormView(form: $0) }
  }
}

struct UpkeepFormView: View {
  @Environment(GarageModel.self) private var model
  let form: UpkeepForm

  var body: some View {
    NavigationStack {
      Group {
        switch form {
        case .newDocument(let vehicle, let type):
          DocumentForm(draft: DocumentDraft(vehicle, type: type, format: model.format)).navigationTitle("New document")
        case .editDocument(let document):
          if let vehicle = model.vehicle(document.vehicleID)?.vehicle {
            let photo = PhotoInput(model.attachments(of: document.id).first)
            DocumentForm(draft: DocumentDraft(vehicle, editing: document, photo: photo, format: model.format)).navigationTitle(document.name)
          }
        case .renew(let document): RenewForm(document: document).navigationTitle("Renew \(document.name)")
        case .newPlan(let vehicle):
          if let snapshot = model.vehicle(vehicle.id) {
            PlanForm(draft: PlanDraft(snapshot, context: model.context, format: model.format)).navigationTitle("Plan a service")
          }
        case .editPlan(let plan):
          if let snapshot = model.vehicle(plan.vehicleID) {
            PlanForm(draft: PlanDraft(snapshot, editing: plan, context: model.context, format: model.format)).navigationTitle(plan.name)
          }
        case .done(let plan):
          if let snapshot = model.vehicle(plan.vehicleID) {
            ExpenseEntry(vehicle: snapshot, kind: .service, plan: plan, item: nil).navigationTitle("Service done")
          }
        case .newPayment(let vehicle):
          PaymentForm(draft: PaymentDraft(vehicle, context: model.context, format: model.format)).navigationTitle("New payment")
        case .editPayment(let payment):
          if let vehicle = (model.vehicle(payment.vehicleID) ?? model.current)?.vehicle {
            PaymentForm(draft: PaymentDraft(vehicle, editing: payment, context: model.context, format: model.format)).navigationTitle(payment.payee)
          }
        case .changeAmount(let payment, let period): AmountForm(payment: payment, period: period).navigationTitle(payment.payee)
        case .newLoan(let vehicle, let payment):
          LoanForm(draft: LoanDraft(vehicle, replacing: payment, context: model.context, format: model.format)).navigationTitle("New loan")
        case .editLoan(let report):
          if let vehicle = model.vehicle(report.loan.vehicleID)?.vehicle {
            LoanForm(draft: LoanDraft(vehicle, editing: report, context: model.context, format: model.format)).navigationTitle(report.loan.name)
          }
        case .payExtra(let report, let amount, let isPayoff):
          ExtraForm(draft: ExtraDraft(report, amount: amount, isPayoff: isPayoff, format: model.format)).navigationTitle(report.loan.name)
        case .editExtra(let report, let entry):
          ExtraForm(draft: ExtraDraft(report, editing: entry, format: model.format)).navigationTitle(report.loan.name)
        case .matchBalance(let report, let entry): BalanceForm(report: report, entry: entry).navigationTitle("Match with the bank")
        }
      }
      .navigationBarTitleDisplayMode(.inline)
      .toolbar { CloseButton() }
      .background(Palette.background.color)
    }
  }
}

// MARK: Documents

private struct DocumentForm: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State var draft: DocumentDraft

  var body: some View {
    EntryPage(saveTitle: draft.isEditing ? "Save changes" : "Save document", isReady: draft.isReady) {
      guard let document = draft.document() else { return }
      await model.save(
        [document], photo: draft.photo.change(for: document.id, .document),
        notice: draft.isEditing ? String(localized: "Changes saved") : String(localized: "\(document.name) saved"), haptic: .success,
        closing: dismiss)
    } content: {
      // Names such as "Driving licence" need a third of the width.
      ChoiceGrid(columns: 3) {
        ForEach(DocumentType.allCases, id: \.self) { type in
          ChoiceTile(name: type.name, symbol: type.symbol, isSelected: draft.type == type) { draft.type = type }
        }
      }
      .haptic(.selection, trigger: draft.type)
      Card {
        VStack(alignment: .leading, spacing: Spacing.s) {
          if draft.type == .other {
            LabeledField("Name") { TextField("Name", text: $draft.title, prompt: Text("Such as roadside help")) }
            Hairline()
          }
          OptionalDayRow(title: "Ends on", day: $draft.expiresOn, suggestion: model.context.today.adding(months: 12))
          Hairline()
          OptionalDayRow(title: "Starts on", day: $draft.startsOn, suggestion: model.context.today)
          if !draft.datesAreInOrder {
            Label("It ends before it starts", systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Palette.overdue.color)
          }
        }
      }
      Card {
        VStack(alignment: .leading, spacing: Spacing.s) {
          LabeledField(draft.type == .insurance ? "Insurer" : "Issued by") {
            TextField(draft.type == .insurance ? "Insurer" : "Issued by", text: $draft.provider, prompt: Text("Optional"))
              .textInputAutocapitalization(.words)
          }
          Hairline()
          LabeledField("Number") {
            TextField("Number", text: $draft.number, prompt: Text("Optional"))
              .textInputAutocapitalization(.characters)
              .autocorrectionDisabled()
              .privacySensitive()
          }
          Hairline()
          MoneyRow(title: String(localized: "Yearly cost"), text: $draft.premium, currency: draft.currency)
        }
      }
      ReminderDaysCard(days: $draft.reminderDays)
      Card {
        VStack(alignment: .leading, spacing: Spacing.s) {
          PhotoRow(input: draft.photo, allowsPDF: true)
          Hairline()
          LabeledField("Note") { TextField("Note", text: $draft.note, prompt: Text("Optional"), axis: .vertical) }
        }
      }
    }
  }
}

private struct ReminderDaysCard: View {
  @Environment(GarageModel.self) private var model
  @Binding var days: Set<Int>

  var body: some View {
    Card {
      VStack(alignment: .leading, spacing: Spacing.s) {
        Text("Remind me before it ends").font(.body.weight(.medium))
        ScrollView(.horizontal) {
          HStack(spacing: Spacing.xs) {
            ForEach(DocumentDraft.reminderChoices, id: \.self) { count in
              Button("\(count) days") { if days.remove(count) == nil { days.insert(count) } }
                .buttonStyle(.chip(isSelected: days.contains(count), on: Palette.background))
            }
          }
        }
        .scrollsAcrossCard()
        if !model.preferences.remindersOn {
          Text("Reminders are off. Turn them on in Settings.").font(.footnote).foregroundStyle(Palette.secondaryText.color)
        }
      }
    }
    .haptic(.selection, trigger: days)
  }
}

/// "Renewed": the new end date and what it cost.
private struct RenewForm: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var until: CalendarDate?
  @State private var cost: String?
  let document: VehicleDocument

  private var currency: Currency { document.premium?.currency ?? model.vehicle(document.vehicleID)?.vehicle.currency ?? "USD" }

  var body: some View {
    let ends = until ?? document.nextExpiry(today: model.context.today)
    let paid = cost ?? document.premium.map { model.format.editable($0.amount, $0.currency.minorDigits) } ?? ""
    let amount = model.format.decimal(from: paid)
    EntryPage(saveTitle: "Renewed", isReady: ends > model.context.today && (amount != nil || paid.isEmpty)) {
      let renewed = document.renewed(until: ends, cost: amount.map { Money($0, currency) }, title: document.name, at: model.context.moment)
      let added: [any VehicleRecord] = renewed.expense.map { [$0] } ?? []
      await model.save(
        [renewed.document] + added, notice: String(localized: "\(document.name) renewed"), haptic: .success,
        undo: { await model.takeBack(added, restoring: [document]) }, closing: dismiss)
    } content: {
      VStack(alignment: .leading, spacing: Spacing.xs) {
        HeroMoneyField(title: String(localized: "What it cost"), text: Binding { paid } set: { cost = $0 }, currency: currency)
        Text("Saved as an expense. Leave it empty if it was free.").font(.footnote).foregroundStyle(Palette.secondaryText.color)
      }
      Card {
        VStack(alignment: .leading, spacing: Spacing.s) {
          DayPicker("New end date", day: Binding { ends } set: { until = $0 }, from: model.context.today)
          if let old = document.expiresOn {
            Text("The old one ends on \(model.format.fullDay(old))").font(.footnote).foregroundStyle(Palette.secondaryText.color)
          }
        }
      }
    }
    .presentationDetents([.medium, .large])
  }
}

// MARK: Service plans

private struct PlanForm: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State var draft: PlanDraft

  var body: some View {
    let items = ServiceItem.allCases.filter { $0 != .chain || draft.vehicle.vehicle.bodyType.isTwoWheeler }
    EntryPage(saveTitle: draft.isEditing ? "Save changes" : "Save plan", isReady: draft.isReady) {
      guard let plan = draft.plan() else { return }
      await model.save(
        [plan], notice: draft.isEditing ? String(localized: "Changes saved") : String(localized: "\(plan.name) planned"), haptic: .success,
        closing: dismiss)
    } content: {
      ChoiceGrid {
        ForEach(items, id: \.self) { item in
          ChoiceTile(name: item.name, symbol: item.symbol, isSelected: draft.item == item) { draft.item = item }
        }
      }
      .haptic(.selection, trigger: draft.item)
      if draft.item == .custom {
        Card { LabeledField("Name") { TextField("Name", text: $draft.name, prompt: Text("Such as coolant")) } }
      }
      Card {
        VStack(alignment: .leading, spacing: Spacing.s) {
          NumberRow(title: String(localized: "Every"), text: $draft.everyDistance, unit: draft.unit.symbol, prompt: "–")
          Hairline()
          Text("Or every, whichever comes first").font(.footnote).foregroundStyle(Palette.secondaryText.color)
          ScrollView(.horizontal) {
            HStack(spacing: Spacing.xs) {
              ForEach(PlanDraft.monthChoices, id: \.self) { months in
                Button("\(months) months") { draft.everyMonths = draft.everyMonths == months ? nil : months }
                  .buttonStyle(.chip(isSelected: draft.everyMonths == months, on: Palette.background))
              }
            }
          }
          .scrollsAcrossCard()
        }
      }
      if !draft.isEditing {
        Text("These are usual figures. The exact ones are in your owner’s manual.")
          .font(.footnote)
          .foregroundStyle(Palette.secondaryText.color)
          .padding(.horizontal, Spacing.xxs)
      }
      Card {
        VStack(alignment: .leading, spacing: Spacing.s) {
          DayPicker("Last done", day: $draft.lastDoneOn, through: model.context.today)
          Hairline()
          NumberRow(title: String(localized: "Odometer then"), text: $draft.lastDoneAt, unit: draft.unit.symbol)
        }
      }
    }
  }
}

// MARK: Recurring payments

struct PaymentForm<Lead: View>: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var draft: PaymentDraft
  @FocusState private var isTypingAmount: Bool
  private let lead: Lead

  /// - Parameter lead: What comes before the form, such as payments that are waiting.
  init(draft: PaymentDraft, @ViewBuilder lead: () -> Lead = { EmptyView() }) {
    _draft = State(initialValue: draft)
    self.lead = lead()
  }

  var body: some View {
    EntryPage(saveTitle: draft.isEditing ? "Save changes" : "Save payment", isReady: draft.isReady) {
      guard let payment = draft.payment() else { return }
      await model.save(
        [payment], notice: draft.isEditing ? String(localized: "Changes saved") : String(localized: "\(payment.payee) added to Due"),
        haptic: .success, closing: dismiss)
    } content: {
      lead
      HeroMoneyField(title: String(localized: "Amount"), text: $draft.amount, currency: draft.currency)
        .focused($isTypingAmount)
        .onTapGesture { isTypingAmount = true }
      Card {
        VStack(alignment: .leading, spacing: Spacing.s) {
          LabeledField("Who do you pay?") {
            TextField("Who do you pay?", text: $draft.payee, prompt: Text("Such as the car cleaner")).textInputAutocapitalization(.words)
          }
          Hairline()
          MenuRow("How often", value: draft.frequency.name, selection: $draft.frequency) {
            ForEach(PaymentFrequency.allCases, id: \.self) { Text($0.name) }
          }
          Hairline()
          DayPicker("Next due on", day: $draft.firstDue)
          if draft.canBeLastDay {
            Toggle("Always the last day of the month", isOn: $draft.isLastDay)
          }
          Text("Then \(draft.laterDates.map { model.format.day($0, today: model.context.today) }.formatted(.list(type: .and)))")
            .font(.footnote)
            .foregroundStyle(Palette.secondaryText.color)
        }
      }
      CategoryPicker(selection: $draft.category)
      Card {
        VStack(alignment: .leading, spacing: Spacing.s) {
          LabeledField("What for?") { TextField("What for?", text: $draft.purpose, prompt: Text("Optional")) }
          if model.vehicles.count > 1 {
            Hairline()
            MenuRow(
              "Vehicle", value: model.vehicle(draft.vehicleID)?.vehicle.name ?? String(localized: "No single vehicle"),
              selection: $draft.vehicleID
            ) {
              ForEach(model.vehicles) { Text($0.vehicle.name).tag(Optional($0.id)) }
              Text("No single vehicle").tag(UUID?.none)
            }
            if draft.vehicleID == nil {
              Text("Paid amounts stay with this payment and are not added to a vehicle’s costs.")
                .font(.footnote)
                .foregroundStyle(Palette.secondaryText.color)
            }
          }
          Hairline()
          CurrencyRow(currency: $draft.currency)
        }
      }
    }
  }
}

/// Another amount for one period.
private struct AmountForm: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var amount: String?
  @FocusState private var isFocused: Bool
  let payment: RecurringPayment
  let period: PaymentPeriod

  var body: some View {
    let text = amount ?? model.format.editable(period.amount.amount, period.amount.currency.minorDigits)
    let value = model.format.decimal(from: text)
    EntryPage(saveTitle: "Save amount", isReady: (value ?? 0) > 0) {
      guard let value else { return }
      await model.save(
        [payment.change(period, to: Money(value, period.amount.currency))], notice: String(localized: "Amount changed for this time"),
        haptic: .success, closing: dismiss)
    } content: {
      VStack(alignment: .leading, spacing: Spacing.xs) {
        HeroMoneyField(title: String(localized: "Amount"), text: Binding { text } set: { amount = $0 }, currency: period.amount.currency)
          .focused($isFocused)
        Text("Only for \(model.format.fullDay(period.dueOn)). Later payments stay at \(model.format.money(payment.amount)).")
          .font(.footnote)
          .foregroundStyle(Palette.secondaryText.color)
      }
    }
    .onAppear { isFocused = true }
    .presentationDetents([.medium, .large])
  }
}
