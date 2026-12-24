import DesignSystem
import SwiftUI
import VehicleCore

/// The Add button's sheet. It opens on fuel with the odometer ready to type.
struct AddSheet: View {
  @Environment(GarageModel.self) private var model
  @State var kind: AddKind
  /// Which vehicle the entry is for. Starts with the one on stage.
  @State private var vehicleID: UUID?

  init(kind: AddKind) { _kind = State(initialValue: kind) }

  var body: some View {
    NavigationStack {
      Group {
        if let vehicle = model.vehicle(vehicleID) ?? model.current {
          EntryForm(kind: kind, vehicle: vehicle, item: nil) { KindPicker(selection: $kind, isElectric: vehicle.vehicle.primaryEnergy == .electric) }
            .id("\(kind.rawValue)-\(vehicle.id)")
            .toolbar { if model.vehicles.count > 1 { vehicleMenu(vehicle) } }
            .accent(vehicle.accent)
        } else {
          ContentUnavailableView("Add a vehicle first", systemImage: "car")
        }
      }
      .background(Palette.background.color)
      .navigationTitle("Add")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar { CloseButton() }
    }
  }

  private func vehicleMenu(_ vehicle: VehicleSnapshot) -> some ToolbarContent {
    ToolbarItem(placement: .topBarTrailing) {
      Menu {
        Picker("Vehicle", selection: Binding { vehicle.id } set: { vehicleID = $0 }) {
          ForEach(model.vehicles) { Text($0.vehicle.name).tag($0.id) }
        }
      } label: {
        HStack(spacing: Spacing.xxs) {
          Text(vehicle.vehicle.name).lineLimit(1)
          Image(systemName: "chevron.up.chevron.down").imageScale(.small)
        }
      }
    }
  }
}

/// Changes an existing entry in the same form it was made with.
struct EditSheet: View {
  @Environment(GarageModel.self) private var model
  let item: LogItem

  var body: some View {
    NavigationStack {
      if let vehicle = model.vehicle(item.vehicleID) {
        EntryForm(kind: item.addKind, vehicle: vehicle, item: item) { EmptyView() }
          .background(Palette.background.color)
          .navigationTitle("Edit")
          .navigationBarTitleDisplayMode(.inline)
          .toolbar { CloseButton() }
          .accent(vehicle.accent)
      }
    }
  }
}

extension LogItem {
  var addKind: AddKind {
    switch self {
    case .energy: .fuel
    case .expense(let expense, _): expense.category == .service ? .service : .expense
    case .reading: .odometer
    }
  }
}

private struct KindPicker: View {
  @Environment(\.accent) private var accent
  @Binding var selection: AddKind
  let isElectric: Bool

  var body: some View {
    ScrollViewReader { reader in
      ScrollView(.horizontal) {
        HStack(spacing: Spacing.xs) {
          ForEach(AddKind.allCases) { kind in
            Button { selection = kind } label: { Label(name(kind), systemImage: symbol(kind)) }
              .buttonStyle(.chip(isSelected: selection == kind))
              .id(kind)
          }
        }
        .padding(.horizontal, Spacing.m)
      }
      .scrollIndicators(.hidden)
      .onAppear { reader.scrollTo(selection, anchor: .center) }
    }
    .haptic(.selection, trigger: selection)
  }

  private func name(_ kind: AddKind) -> LocalizedStringKey {
    switch kind {
    case .fuel: isElectric ? "Charge" : "Fuel"
    case .service: "Service"
    case .expense: "Expense"
    case .payment: "Payment"
    case .odometer: "Odometer"
    }
  }

  private func symbol(_ kind: AddKind) -> String {
    switch kind {
    case .fuel: isElectric ? "bolt.car.fill" : "fuelpump.fill"
    case .service: "wrench.and.screwdriver.fill"
    case .expense: "bag.fill"
    case .payment: "arrow.triangle.2.circlepath"
    case .odometer: "gauge.with.dots.needle.33percent"
    }
  }
}

/// Holds the draft of one kind of entry and saves it.
private struct EntryForm<Header: View>: View {
  let kind: AddKind
  let vehicle: VehicleSnapshot
  let item: LogItem?
  @ViewBuilder let header: Header

  var body: some View {
    switch kind {
    case .fuel: FuelEntry(vehicle: vehicle, item: item, header: header)
    case .odometer: OdometerEntry(vehicle: vehicle, item: item, header: header)
    case .service, .expense: ExpenseEntry(vehicle: vehicle, kind: kind, item: item, header: header)
    case .payment: PaymentEntry(vehicle: vehicle, header: header)
    }
  }
}

/// The scrolling page and the save button that every entry form shares.
struct EntryPage<Header: View, Content: View, Extra: View>: View {
  let header: Header
  let saveTitle: LocalizedStringKey
  let isReady: Bool
  let save: () async -> Void
  @ViewBuilder let content: Content
  @ViewBuilder let extraButton: Extra
  @State private var isSaving = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.m) {
        header.padding(.horizontal, -Spacing.m)
        content
      }
      .padding(Spacing.m)
      .frame(maxWidth: 640)
      .frame(maxWidth: .infinity)
    }
    .scrollDismissesKeyboard(.interactively)
    .bottomBar {
      HStack(spacing: Spacing.xs) {
        extraButton
        Button(saveTitle) {
          Task {
            isSaving = true
            await save()
            isSaving = false
          }
        }
        .buttonStyle(.primary)
        .disabled(!isReady || isSaving)
      }
    }
  }
}

private struct FuelEntry<Header: View>: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var draft: FillDraft?
  @FocusState private var focus: FuelForm.Field?
  let vehicle: VehicleSnapshot
  let item: LogItem?
  let header: Header

  var body: some View {
    ZStack {
      if let draft {
        EntryPage(header: header, saveTitle: saveTitle(draft), isReady: draft.isReady) {
          let id = item?.id
          let records = draft.records()
          guard let owner = id ?? records.first?.id else { return }
          await model.save(
            records, photo: draft.photo.change(for: owner, .energyEntry), notice: savedText(draft), haptic: .save,
            closing: dismiss)
        } content: {
          FuelForm(draft: draft, focus: $focus)
        } extraButton: {
          if let next { Button("Next") { focus = next }.buttonStyle(.next) }
        }
        .onAppear { if item == nil { focus = .odometer } }
      }
    }
    .onAppear { if draft == nil { draft = makeDraft() } }
  }

  /// The decimal pad has no return key, so this moves on. A repeat fill needs two fields.
  private var next: FuelForm.Field? {
    switch focus {
    case .odometer: .quantity
    case .quantity: draft?.price.isEmpty == true ? .total : nil
    default: nil
    }
  }

  private func makeDraft() -> FillDraft {
    guard case .energy(let entry)? = item else { return FillDraft(vehicle, context: model.context, format: model.format) }
    return FillDraft(
      vehicle, editing: entry, photo: PhotoInput(model.attachments(of: entry.id).first), context: model.context,
      format: model.format)
  }

  private func saveTitle(_ draft: FillDraft) -> LocalizedStringKey {
    if draft.isEditing { return "Save changes" }
    return draft.isElectric ? "Save charge" : "Save fill-up"
  }

  private func savedText(_ draft: FillDraft) -> String {
    if draft.isEditing { return String(localized: "Changes saved") }
    return draft.isElectric ? String(localized: "Charge saved") : String(localized: "Fill-up saved")
  }
}

private struct OdometerEntry<Header: View>: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var input: OdometerInput?
  @State private var date = Date()
  let vehicle: VehicleSnapshot
  let item: LogItem?
  let header: Header

  var body: some View {
    ZStack {
      if let input {
        EntryPage(header: header, saveTitle: "Save reading", isReady: input.isReady) {
          await model.save(records(input), notice: String(localized: "Odometer updated"), haptic: .success, closing: dismiss)
        } content: {
          Card { OdometerInputView(input: input, focusesFirst: item == nil) }
          Card { DatePicker("Date", selection: $date, in: ...model.context.now()) }
        } extraButton: {
          EmptyView()
        }
        .onChange(of: date) { input.moment = Moment(date: date, timeZoneID: input.moment.timeZoneID) }
      }
    }
    .onAppear { if input == nil { start() } }
  }

  private func start() {
    if case .reading(let reading)? = item {
      date = reading.moment.date
      let value: Distance =
        switch reading.kind {
        case .manual(let value): value
        case .replacement(_, let start): start
        }
      input = OdometerInput(vehicle, reading: value, moment: reading.moment, replacing: reading.id, format: model.format)
    } else {
      date = model.context.now()
      input = OdometerInput(vehicle, moment: model.context.moment, format: model.format)
    }
  }

  private func records(_ input: OdometerInput) -> [any VehicleRecord] {
    guard let distance = input.distance else { return [] }
    var reading: OdometerReading
    if case .reading(let original)? = item {
      reading = original
      if case .replacement(let old, _) = original.kind {
        reading.kind = .replacement(oldFinal: old, newStart: distance)
      } else {
        reading.kind = .manual(distance)
      }
      reading.moment = input.moment
    } else {
      reading = OdometerReading(vehicleID: vehicle.id, moment: input.moment, kind: .manual(distance))
    }
    return [reading] + (input.replacement(for: vehicle.id).map { [$0] } ?? [])
  }
}

/// A round secondary button next to the main one.
private struct NextButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.headline)
      .foregroundStyle(Palette.text.color)
      .padding(.horizontal, Spacing.l)
      .frame(minHeight: minimumTouchTarget + Spacing.xs)
      .background(Palette.card.color, in: .capsule)
      .opacity(configuration.isPressed ? 0.7 : 1)
      .contentShape(.capsule)
  }
}

extension ButtonStyle where Self == NextButtonStyle {
  fileprivate static var next: NextButtonStyle { NextButtonStyle() }
}
