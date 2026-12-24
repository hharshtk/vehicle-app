import DesignSystem
import SwiftUI
import VehicleCore

/// Every detail of a vehicle, including the ones first run never asks for.
struct VehicleEditView: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(\.dynamicTypeSize) private var textSize
  @State private var draft: VehicleDraft?
  let vehicle: Vehicle

  var body: some View {
    NavigationStack {
      if let draft { form(draft) }
    }
    .onAppear { if draft == nil { draft = VehicleDraft(vehicle, region: model.context.region, format: model.format) } }
  }

  private func form(_ draft: VehicleDraft) -> some View {
    @Bindable var draft = draft
    return GarageForm {
      Section {
        VStack(spacing: Spacing.m) {
          CarStageView(type: draft.bodyType, paint: draft.paint).frame(height: 190)
          BodyTypePicker(selection: $draft.bodyType)
          PaintPicker(selection: $draft.paint)
        }
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: Spacing.m, trailing: 0))
        .listRowBackground(Color.clear)
      }
      Section {
        row("Name") { TextField("Name", text: $draft.name, prompt: Text(draft.suggestedName)) }
        row("Make") { TextField("Make", text: $draft.make, prompt: Text("Optional")) }
        row("Model") { TextField("Model", text: $draft.model, prompt: Text("Optional")) }
        row("Year") { TextField("Year", text: $draft.year, prompt: Text("Optional")).keyboardType(.numberPad) }
        row("Registration") {
          TextField("Registration", text: $draft.registration, prompt: Text("Optional")).textInputAutocapitalization(.characters).autocorrectionDisabled()
        }
      }
      Section {
        Picker("Runs on", selection: Binding { draft.primary } set: { draft.choose($0) }) {
          ForEach(EnergySource.allCases, id: \.self) { Text($0.name) }
        }
        row(draft.primary == .electric ? "Battery" : "Tank") { capacity($draft.capacity, draft.unit(for: draft.primary)) }
        Picker("Also runs on", selection: $draft.second) {
          Text("Nothing else").tag(EnergySource?.none)
          ForEach(EnergySource.allCases.filter { $0 != draft.primary }, id: \.self) { Text($0.name).tag(Optional($0)) }
        }
        if let second = draft.second {
          row(second == .electric ? "Battery" : "Second tank") { capacity($draft.secondCapacity, draft.unit(for: second)) }
        } else if draft.primary != .electric {
          Toggle("Hybrid without a plug", isOn: $draft.isHybrid)
        }
      } footer: {
        if draft.second != nil {
          Text("With two fuels the app shows cost per distance. One odometer cannot tell which fuel took you how far.").foregroundStyle(Palette.textSecondary.color)
        }
      }
      Section {
        UnitRows(draft: draft)
      } header: {
        Text("Units and currency")
      } footer: {
        Text("Entries keep the units they were typed in.").foregroundStyle(Palette.textSecondary.color)
      }
      Section {
        row("Odometer at the start") { number($draft.odometer, draft.odometerUnit.symbol) }
        row("Usual distance a month") { number($draft.expectedMonthly, draft.distanceUnit.symbol) }
      } footer: {
        Text("The usual distance predicts services until the app has seen enough readings.").foregroundStyle(Palette.textSecondary.color)
      }
    }
    .navigationTitle("Edit vehicle")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      CloseButton()
      ToolbarItem(placement: .confirmationAction) {
        Button("Save") { Task { await save(draft) } }.disabled(!draft.isComplete)
      }
    }
  }

  /// The name is never cut off: the field gets the rest of the row. Very large text has a line of its own.
  private func row(_ title: LocalizedStringKey, @ViewBuilder field: () -> some View) -> some View {
    LabeledContent { field().multilineTextAlignment(.trailing).accessibilityLabel(Text(title)) } label: {
      Text(title).fixedSize(horizontal: !textSize.isAccessibilitySize, vertical: false)
    }
  }

  private func number(_ text: Binding<String>, _ unit: String) -> some View {
    HStack(spacing: Spacing.xxs) {
      TextField("0", text: text).keyboardType(.decimalPad)
      Text(unit).foregroundStyle(Palette.secondaryText.color).accessibilityHidden(true)
    }
  }

  private func capacity(_ text: Binding<String>, _ unit: QuantityUnit) -> some View { number(text, unit.symbol) }

  private func save(_ draft: VehicleDraft) async {
    guard let changed = draft.vehicle(at: vehicle.startedAt) else { return }
    await model.save([changed], notice: String(localized: "Changes saved"), haptic: .success, closing: dismiss)
  }
}
