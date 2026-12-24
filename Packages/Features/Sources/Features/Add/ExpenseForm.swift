import DesignSystem
import SwiftUI
import VehicleCore

/// Saves a service or another cost, new or edited.
struct ExpenseEntry<Header: View>: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var draft: ExpenseDraft?
  let vehicle: VehicleSnapshot
  let kind: AddKind
  var plan: ServicePlan?
  let item: LogItem?
  let header: Header

  var body: some View {
    ZStack {
      if let draft {
        EntryPage(header: header, saveTitle: saveTitle(draft), isReady: draft.isReady) {
          let records = draft.records()
          guard let id = records.first?.id else { return }
          await model.save(
            records, photo: draft.photo.change(for: id, .expense), notice: savedText(draft), haptic: .success, closing: dismiss)
        } content: {
          ExpenseForm(draft: draft)
        } extraButton: {
          EmptyView()
        }
      }
    }
    .onAppear {
      guard draft == nil else { return }
      draft = ExpenseDraft(
        vehicle, isService: kind == .service, completing: plan, editing: item,
        photo: PhotoInput(item.flatMap { model.attachments(of: $0.id).first }), context: model.context, format: model.format)
    }
  }

  private func saveTitle(_ draft: ExpenseDraft) -> LocalizedStringKey {
    if draft.isEditing { return "Save changes" }
    return draft.isService ? "Save service" : "Save expense"
  }

  private func savedText(_ draft: ExpenseDraft) -> String {
    if draft.isEditing { return String(localized: "Changes saved") }
    return draft.isService ? String(localized: "Service saved") : String(localized: "Expense saved")
  }
}

private struct ExpenseForm: View {
  @Environment(GarageModel.self) private var model
  @Bindable var draft: ExpenseDraft
  @FocusState private var isTypingAmount: Bool
  @State private var showsMore = false

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.m) {
      if draft.isService {
        JobPicker(draft: draft)
        amount
        Card { OdometerInputView(input: draft.odometer) }
      } else {
        amount
        CategoryPicker(selection: $draft.category)
      }
      Card {
        VStack(alignment: .leading, spacing: Spacing.s) {
          if !draft.isService {
            LabeledField("What was it?") { TextField("What was it?", text: $draft.title, prompt: Text(categoryName)) }
            Divider()
          }
          LabeledField(draft.isService ? "Workshop" : "Paid to") {
            TextField(draft.isService ? "Workshop" : "Paid to", text: $draft.vendor, prompt: Text("Optional")).textInputAutocapitalization(.words)
          }
          Divider()
          DatePicker("Date", selection: $draft.date, in: ...model.context.now())
        }
      }
      DisclosureGroup(isExpanded: $showsMore) {
        VStack(spacing: Spacing.m) {
          if !draft.isService { Card { OdometerInputView(input: draft.odometer) } }
          Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
              OptionalDayRow(title: "Warranty ends", day: $draft.warrantyEnds, suggestion: model.context.today.adding(months: 12))
              Divider()
              PhotoRow(input: draft.photo)
              Divider()
              LabeledField("Note") { TextField("Note", text: $draft.note, prompt: Text("Optional"), axis: .vertical) }
              Divider()
              CurrencyRow(currency: $draft.currency)
            }
          }
        }
        .padding(.top, Spacing.xs)
      } label: {
        Text("More").frame(minHeight: minimumTouchTarget)
      }
    }
    .onAppear { if !draft.isEditing && !draft.isService { isTypingAmount = true } }
  }

  private var amount: some View {
    Card {
      MoneyField(title: String(localized: "Amount"), text: $draft.amount, currency: draft.currency)
        .focused($isTypingAmount)
        .onTapGesture { isTypingAmount = true }
    }
  }

  private var categoryName: String { String(localized: model.style(.expense(draft.category)).name) }
}

/// Which jobs a service included.
private struct JobPicker: View {
  @Environment(GarageModel.self) private var model
  @Bindable var draft: ExpenseDraft
  @State private var isNaming = false
  @State private var name = ""

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.xs) {
      Text("What was done?").font(.headline).accessibilityAddTraits(.isHeader)
      ChoiceGrid {
        ForEach(draft.jobs) { job in
          ChoiceTile(
            name: job.name, symbol: job.item.symbol, color: Palette.service.color, isSelected: draft.chosen.contains(job)
          ) { draft.toggle(job) }
        }
        ChoiceTile(name: String(localized: "Other"), symbol: "plus", isSelected: false) { isNaming = true }
      }
      ForEach(draft.completedPlans) { plan in
        Label("Starts your \(plan.name) plan again", systemImage: "checkmark.circle.fill")
          .font(.footnote)
          .foregroundStyle(Palette.secondaryText.color)
      }
    }
    .haptic(.selection, trigger: draft.chosen)
    .alert("What else was done?", isPresented: $isNaming) {
      TextField("Such as wipers", text: $name)
      Button("Add") {
        draft.addJob(named: name)
        name = ""
      }
      Button("Cancel", role: .cancel) { name = "" }
    }
  }
}

/// The kinds of cost the app knows, the owner's own, and a tile to add one.
struct CategoryPicker: View {
  @Environment(GarageModel.self) private var model
  @Binding var selection: ExpenseCategory
  @State private var isNaming = false
  @State private var name = ""

  static let usual: [ExpenseCategory] = [.repair, .cleaning, .insurance, .tax, .accessories, .tolls, .parking, .fines]

  var body: some View {
    ChoiceGrid {
      ForEach(Self.usual + model.contents.categories.map { .custom($0.id) }, id: \.self) { category in
        let style = model.style(.expense(category))
        ChoiceTile(
          name: String(localized: style.name), symbol: style.symbol, color: style.color.color, isSelected: selection == category
        ) { selection = category }
      }
      ChoiceTile(name: String(localized: "New"), symbol: "plus", isSelected: false) { isNaming = true }
    }
    .haptic(.selection, trigger: selection)
    .alert("New category", isPresented: $isNaming) {
      TextField("Name", text: $name)
      Button("Add") { add() }
      Button("Cancel", role: .cancel) { name = "" }
    }
  }

  private func add() {
    let category = CustomCategory(name: name.trimmingCharacters(in: .whitespacesAndNewlines))
    name = ""
    guard !category.name.isEmpty else { return }
    Task { if await model.save([category]) { selection = .custom(category.id) } }
  }
}
