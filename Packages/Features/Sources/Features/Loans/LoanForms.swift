import DesignSystem
import SwiftUI
import VehicleCore

/// Loan behind the Add button: a new one, or more money for the one that is being paid.
struct LoanTab: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  let vehicle: VehicleSnapshot

  var body: some View {
    if let report = vehicle.loans.first(where: { !$0.isFinished }) {
      ExtraForm(draft: ExtraDraft(report, format: model.format)) {
        LinkRow(
          title: String(localized: "\(model.format.wholeMoney(report.balance)) left"), detail: String(localized: "See the whole loan"),
          symbol: CategoryStyle.loan.symbol, color: CategoryStyle.loan.color
        ) { router.sheet = .loan(report.id) }
      }
    } else {
      LoanForm(draft: LoanDraft(vehicle.vehicle, context: model.context, format: model.format))
    }
  }
}

/// Three numbers and a date. The interest rate follows from them.
struct LoanForm: View {
  private enum Field { case principal, instalment, months }

  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State var draft: LoanDraft
  @FocusState private var focus: Field?

  private static let monthChoices = [24, 36, 48, 60, 84]

  var body: some View {
    let words = model.format.loanWords
    let preview = draft.preview
    EntryPage(saveTitle: draft.isEditing ? "Save changes" : "Save loan", isReady: preview != nil) {
      guard let records = draft.records() else { return }
      await model.save(
        records, notice: draft.isEditing ? String(localized: "Changes saved") : String(localized: "Loan saved"), haptic: .success, closing: dismiss)
    } content: {
      HeroMoneyField(title: String(localized: "How much did you borrow?"), text: $draft.principal, currency: draft.currency)
        .focused($focus, equals: .principal)
        .onTapGesture { focus = .principal }
      Card {
        VStack(alignment: .leading, spacing: Spacing.s) {
          NumberRow(
            title: words.one, text: $draft.instalment, unit: model.format.symbol(draft.currency), isCalculated: draft.isCalculated(.instalment)
          )
          .focused($focus, equals: .instalment)
          Hairline()
          NumberRow(title: words.count, text: $draft.months).focused($focus, equals: .months)
          ScrollView(.horizontal) {
            HStack(spacing: Spacing.xs) {
              ForEach(Self.monthChoices, id: \.self) { months in
                Button("\(months / 12) years") { draft.months = String(months) }
                  .buttonStyle(.chip(isSelected: draft.months == String(months), on: Palette.background))
              }
            }
          }
          .scrollsAcrossCard()
          Hairline()
          NumberRow(title: String(localized: "Interest a year"), text: $draft.rate, unit: "%", isCalculated: draft.isCalculated(.rate))
          if let problem = draft.problem {
            Label(problem, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Palette.critical.color)
          }
        }
      }
      Card {
        VStack(alignment: .leading, spacing: Spacing.s) {
          LabeledContent {
            DayPicker("", day: $draft.firstDue).labelsHidden().accessibilityLabel(words.first)
          } label: {
            Text(words.first)
          }
          if draft.canBeLastDay { Toggle("Always the last day of the month", isOn: $draft.isLastDay) }
          Hairline()
          Toggle("The bank takes it by itself", isOn: $draft.isAutomatic)
          Text(
            draft.isAutomatic
              ? "Each one counts as paid on its day. A reminder comes 3 days before."
              : "You mark each one as paid. A reminder comes on the day."
          )
          .font(.footnote)
          .foregroundStyle(Palette.textSecondary.color)
        }
      }
      if let preview { LoanPreview(report: preview, isNew: !draft.isEditing) }
      Card {
        VStack(alignment: .leading, spacing: Spacing.s) {
          LabeledField("Lender") {
            TextField("Lender", text: $draft.lender, prompt: Text("Optional")).textInputAutocapitalization(.words)
          }
          Hairline()
          LabeledField("Note") { TextField("Note", text: $draft.note, prompt: Text("Optional"), axis: .vertical) }
          if draft.canChangeCurrency {
            Hairline()
            CurrencyRow(currency: $draft.currency)
          }
        }
      }
    } extraButton: {
      if let next { Button("Next") { focus = next }.buttonStyle(.secondary) }
    }
    .onAppear { if !draft.isEditing { focus = .principal } }
  }

  /// The decimal pad has no return key.
  private var next: Field? {
    switch focus {
    case .principal: .instalment
    case .instalment: .months
    default: nil
    }
  }
}

/// What the loan looks like with what is typed, so a mistake shows before it is saved.
private struct LoanPreview: View {
  @Environment(GarageModel.self) private var model
  let report: LoanReport
  let isNew: Bool

  var body: some View {
    let format = model.format
    VStack(alignment: .leading, spacing: Spacing.xxs) {
      if report.isFinished {
        Text("This loan is already paid off").font(.headline)
      } else {
        Text("\(format.wholeMoney(report.balance)) left").font(.headline)
        if let end = report.endsOn { Text("Loan-free in \(format.month(end)) · \(format.loanWords.left(report.openCount))") }
      }
      if isNew, report.paidCount > 0 { Text(format.loanWords.alreadyPaid(report.paidCount)) }
    }
    .font(.subheadline)
    .foregroundStyle(Palette.textSecondary.color)
    .monospacedDigit()
    .padding(.horizontal, Spacing.xxs)
    .accessibilityElement(children: .combine)
  }
}

/// More than the monthly payment, with what it saves while it is typed.
struct ExtraForm<Lead: View>: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @FocusState private var isFocused: Bool
  @State private var draft: ExtraDraft
  private let lead: Lead

  init(draft: ExtraDraft, @ViewBuilder lead: () -> Lead = { EmptyView() }) {
    _draft = State(initialValue: draft)
    self.lead = lead()
  }

  var body: some View {
    let entry = draft.entry()
    EntryPage(saveTitle: draft.isEditing ? "Save changes" : draft.isPayoff ? "Pay it off" : "Save payment", isReady: entry != nil) {
      if let entry { await save(entry) }
    } content: {
      lead
      if !draft.isEditing {
        Picker("What did you pay?", selection: $draft.isPayoff) {
          Text("Extra").tag(false)
          Text("Everything that is left").tag(true)
        }
        .pickerStyle(.segmented)
        .haptic(.selection, trigger: draft.isPayoff)
      }
      VStack(alignment: .leading, spacing: Spacing.xs) {
        HeroMoneyField(
          title: draft.isPayoff ? String(localized: "What the lender asks for") : String(localized: "Extra payment"), text: $draft.amount, currency: draft.currency
        )
        .focused($isFocused)
        .onTapGesture { isFocused = true }
        if draft.isPayoff {
          Text("The estimate is filled in. The lender’s exact figure is in the foreclosure letter.").font(.footnote).foregroundStyle(Palette.textSecondary.color)
        } else if draft.isTooMuch {
          Label("That is all that is left, or more. Choose “Everything that is left”.", systemImage: "exclamationmark.triangle.fill")
            .font(.footnote)
            .foregroundStyle(Palette.critical.color)
        }
      }
      if !draft.isPayoff {
        ChoiceGrid(columns: 2) {
          ChoiceTile(name: String(localized: "Finish sooner"), symbol: "flag.checkered", isSelected: draft.effect == .shorter) { draft.effect = .shorter }
          ChoiceTile(name: model.format.loanWords.lower, symbol: "arrow.down.circle", isSelected: draft.effect == .lower) { draft.effect = .lower }
        }
        .haptic(.selection, trigger: draft.effect)
      }
      if let plan = draft.plan { PlanResult(plan: plan).monospacedDigit() }
      Card {
        VStack(alignment: .leading, spacing: Spacing.s) {
          DayPicker("Paid on", day: $draft.day, from: draft.earliest, through: draft.report.today)
          Hairline()
          MoneyRow(title: String(localized: "Fee of the lender"), text: $draft.fee, currency: draft.currency)
          Text("Some lenders charge for paying early. It is not part of the amount above.").font(.footnote).foregroundStyle(Palette.textSecondary.color)
        }
      }
      if draft.isEditing, let entry { DeleteEntryButton(entry: entry) }
    }
    .onAppear { if draft.amount.isEmpty { isFocused = true } }
  }

  private func save(_ entry: LoanEntry) async {
    let model = model
    // A changed entry cannot be taken back, only changed again.
    var undo: (@MainActor () async -> Void)?
    if !draft.isEditing { undo = { await model.takeBack([entry]) } }
    await model.save([entry], notice: saved, haptic: .success, undo: undo, closing: dismiss)
  }

  private var saved: String {
    draft.isEditing ? String(localized: "Changes saved") : draft.isPayoff ? String(localized: "Loan paid off") : String(localized: "Extra payment saved")
  }
}

/// What the lender says is left. It puts the estimate right from that day on.
struct BalanceForm: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @FocusState private var isFocused: Bool
  @State private var amount: String?
  @State private var day: CalendarDate?
  let report: LoanReport
  let entry: LoanEntry?

  var body: some View {
    let currency = report.loan.currency
    let text = amount ?? entry.map { model.format.editable($0.amount.amount, currency.minorDigits) } ?? ""
    let date = day ?? entry?.on ?? report.today
    let money = model.format.decimal(from: text).map { Money($0, currency) }
    let isTooMuch = money.map { $0.minorUnits > report.loan.principal.minorUnits } ?? false
    EntryPage(saveTitle: entry == nil ? "Save" : "Save changes", isReady: (money?.minorUnits ?? 0) > 0 && !isTooMuch) {
      if let money { await save(money, on: date) }
    } content: {
      VStack(alignment: .leading, spacing: Spacing.xs) {
        HeroMoneyField(title: String(localized: "What the bank says is left"), text: Binding { text } set: { amount = $0 }, currency: currency)
          .focused($isFocused)
          .onTapGesture { isFocused = true }
        if isTooMuch {
          Label("That is more than you borrowed.", systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Palette.critical.color)
        } else {
          Text("The app’s estimate is \(model.format.wholeMoney(report.balance)). Look for “principal outstanding” on your statement.")
            .font(.footnote)
            .foregroundStyle(Palette.textSecondary.color)
        }
      }
      Card {
        DayPicker("Date of the statement", day: Binding { date } set: { day = $0 }, from: min(report.loan.firstDue.adding(months: -1), date), through: report.today)
      }
      if let entry { DeleteEntryButton(entry: entry) }
    }
    .onAppear { if entry == nil { isFocused = true } }
    .presentationDetents([.medium, .large])
  }

  private func save(_ money: Money, on day: CalendarDate) async {
    let model = model
    var changed = entry ?? LoanEntry(loanID: report.id, kind: .balance, on: day, amount: money)
    changed.on = day
    changed.amount = money
    let matched = changed
    var undo: (@MainActor () async -> Void)?
    if entry == nil { undo = { await model.takeBack([matched]) } }
    await model.save([matched], notice: String(localized: "Matched with the bank"), haptic: .success, undo: undo, closing: dismiss)
  }
}

private struct DeleteEntryButton: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  let entry: LoanEntry

  var body: some View {
    Button("Delete", role: .destructive) {
      dismiss()
      Task { await model.delete([entry], notice: String(localized: "Entry deleted")) }
    }
    .buttonStyle(.quiet(Palette.critical))
    .frame(maxWidth: .infinity)
  }
}
