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
          EntryForm(kind: kind, vehicle: vehicle, item: nil)
            .id("\(kind.rawValue)-\(vehicle.id)")
            .safeAreaBar(edge: .top) { KindPicker(selection: $kind, isElectric: vehicle.vehicle.primaryEnergy == .electric) }
            .toolbar { if model.vehicles.count > 1 { vehicleMenu(vehicle) } }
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
        EntryForm(kind: item.addKind, vehicle: vehicle, item: item)
          .background(Palette.background.color)
          .navigationTitle("Edit")
          .navigationBarTitleDisplayMode(.inline)
          .toolbar { CloseButton() }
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

/// All kinds of entry at once, at equal width. It stays in place while the form scrolls.
private struct KindPicker: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Namespace private var highlight
  @Binding var selection: AddKind
  let isElectric: Bool

  var body: some View {
    HStack(spacing: Spacing.xxs) {
      ForEach(AddKind.allCases) { kind in
        Button { selection = kind } label: { label(kind) }
          .buttonStyle(.plain)
          .accessibilityAddTraits(selection == kind ? .isSelected : [])
      }
    }
    // Five equal columns have no room for larger text. A long press shows the name in large.
    .dynamicTypeSize(...DynamicTypeSize.xLarge)
    .padding(.horizontal, Spacing.m)
    .padding(.bottom, Spacing.xs)
    .frame(maxWidth: 640)
    .animation(Motion.tap.animation(reduceMotion: reduceMotion), value: selection)
    .haptic(.selection, trigger: selection)
  }

  private func label(_ kind: AddKind) -> some View {
    let isSelected = selection == kind
    return VStack(spacing: Spacing.xxs) {
      Image(systemName: symbol(kind)).font(.body).frame(height: 22)
      Text(name(kind)).font(.caption.weight(isSelected ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.75)
    }
    .foregroundStyle(isSelected ? Palette.textPrimary.color : Palette.textSecondary.color)
    .padding(.horizontal, 2)
    .frame(maxWidth: .infinity, minHeight: 56)
    .background {
      if isSelected {
        RoundedRectangle(cornerRadius: Radius.control).fill(Palette.raised.color).matchedGeometryEffect(id: "highlight", in: highlight)
      }
    }
    .contentShape(.rect)
    .accessibilityShowsLargeContentViewer { Label(name(kind), systemImage: symbol(kind)) }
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
private struct EntryForm: View {
  let kind: AddKind
  let vehicle: VehicleSnapshot
  let item: LogItem?

  var body: some View {
    switch kind {
    case .fuel: FuelEntry(vehicle: vehicle, item: item)
    case .odometer: OdometerEntry(vehicle: vehicle, item: item)
    case .service, .expense: ExpenseEntry(vehicle: vehicle, kind: kind, item: item)
    case .payment: PaymentEntry(vehicle: vehicle)
    }
  }
}

/// The scrolling page and the save button that every entry form shares.
struct EntryPage<Content: View, Extra: View>: View {
  let saveTitle: LocalizedStringKey
  let isReady: Bool
  let save: () async -> Void
  let content: Content
  let extraButton: Extra
  @State private var isSaving = false

  init(
    saveTitle: LocalizedStringKey, isReady: Bool, save: @escaping () async -> Void, @ViewBuilder content: () -> Content,
    @ViewBuilder extraButton: () -> Extra = { EmptyView() }
  ) {
    (self.saveTitle, self.isReady, self.save) = (saveTitle, isReady, save)
    self.content = content()
    self.extraButton = extraButton()
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.l) { content }
        .padding(.horizontal, Spacing.margin)
        .padding(.top, Spacing.s)
        .padding(.bottom, Spacing.l)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
    }
    .scrollDismissesKeyboard(.interactively)
    .toggleStyle(SwitchStyle())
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

private struct FuelEntry: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var draft: FillDraft?
  @FocusState private var focus: FuelForm.Field?
  @Environment(Router.self) private var router: Router?
  let vehicle: VehicleSnapshot
  let item: LogItem?

  var body: some View {
    ZStack {
      if let draft {
        EntryPage(saveTitle: saveTitle(draft), isReady: draft.isReady) {
          let id = item?.id
          let records = draft.records()
          guard let owner = id ?? records.first?.id else { return }
          await model.save(
            records, photo: draft.photo.change(for: owner, .energyEntry), notice: savedText(draft), haptic: .success, onStage: isOnStage,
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

  /// The vehicle can only answer while it is on screen. A correction in the log gets the usual message.
  private var isOnStage: Bool { item == nil && router?.tab == .garage && model.current?.id == vehicle.id }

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

private struct OdometerEntry: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var input: OdometerInput?
  @State private var date = Date()
  let vehicle: VehicleSnapshot
  let item: LogItem?

  var body: some View {
    ZStack {
      if let input {
        EntryPage(saveTitle: "Save reading", isReady: input.isReady) {
          await model.save(records(input), notice: String(localized: "Odometer updated"), haptic: .success, closing: dismiss)
        } content: {
          OdometerInputView(input: input, isHero: true, focusesFirst: item == nil)
          Card { MomentRow(date: $date, latest: model.context.now()) }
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
      .background(Palette.raised.color, in: .capsule)
      .opacity(configuration.isPressed ? 0.7 : 1)
      .contentShape(.capsule)
  }
}

extension ButtonStyle where Self == NextButtonStyle {
  fileprivate static var next: NextButtonStyle { NextButtonStyle() }
}
