import DesignSystem
import SwiftUI
import VehicleCore

struct FuelForm: View {
  enum Field: Hashable { case odometer, quantity, price, total, station, note }

  @Environment(GarageModel.self) private var model
  @Bindable var draft: FillDraft
  @FocusState.Binding var focus: Field?
  @State private var showsMore = false
  @State private var showsCurrencies = false

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.m) {
      OdometerInputView(input: draft.odometer, isHero: true).focused($focus, equals: .odometer)
      if draft.vehicle.vehicle.energySources.count > 1 {
        EnergyPicker(
          title: "Fuel", sources: draft.vehicle.vehicle.energySources,
          selection: Binding { draft.source } set: { draft.choose($0) })
      }
      Card {
        HStack(spacing: Spacing.m) {
          TankView(draft.source.tank, level: draft.level).padding(.vertical, Spacing.xxs)
          VStack(spacing: Spacing.xxs) {
            field(.quantity, .quantity, title: draft.unit.name, unit: draft.unit.symbol)
            Hairline()
            field(.total, .total, title: String(localized: "Total"), unit: model.format.symbol(draft.currency))
            Hairline()
            field(.price, .unitPrice, title: draft.unit.priceLabel, unit: model.format.symbol(draft.currency))
          }
        }
        .padding(.vertical, -Spacing.xxs)
      }
      Card {
        Toggle(isOn: $draft.isFull) {
          VStack(alignment: .leading, spacing: 2) {
            Text(draft.isElectric ? "Charged to my usual level" : "Full tank").font(.body.weight(.medium))
            Text(draft.isFull ? "Counts towards your mileage" : "Adds to the next full one")
              .font(.footnote)
              .foregroundStyle(Palette.secondaryText.color)
          }
        }
        .haptic(.selection, trigger: draft.isFull)
      }
      more
    }
    .sheet(isPresented: $showsCurrencies) {
      NavigationStack { CurrencyList(selection: Binding { draft.currency } set: { draft.choose($0) }) }
    }
  }

  private func field(_ focused: Field, _ part: FillCalculator.Field, title: String, unit: String) -> some View {
    NumberRow(
      title: title, text: Binding { draft[part] } set: { draft.type($0, for: part) }, unit: unit,
      isCalculated: draft.calculated == part
    )
    .focused($focus, equals: focused)
    .onTapGesture { focus = focused }
    .accessibilityIdentifier(part.rawValue)
  }

  private var more: some View {
    DisclosureGroup(isExpanded: $showsMore) {
      Card {
        VStack(alignment: .leading, spacing: Spacing.s) {
          DatePicker("Date", selection: $draft.date, in: ...model.context.now())
          Hairline()
          LabeledField(draft.isElectric ? "Charging station" : "Station") {
            TextField("Station", text: $draft.station, prompt: Text("Optional")).focused($focus, equals: .station)
          }
          Hairline()
          PhotoRow(input: draft.photo)
          Hairline()
          LabeledField("Note") {
            TextField("Note", text: $draft.note, prompt: Text("Optional"), axis: .vertical).focused($focus, equals: .note)
          }
          Hairline()
          Toggle(isOn: $draft.missedPrevious) {
            VStack(alignment: .leading, spacing: 2) {
              Text(draft.isElectric ? "I missed a charge before this" : "I missed a fill-up before this")
              Text("Leaves this tank out of your mileage").font(.footnote).foregroundStyle(Palette.secondaryText.color)
            }
          }
          Hairline()
          Button { showsCurrencies = true } label: {
            LabeledContent("Currency", value: draft.currency.rawValue).frame(minHeight: minimumTouchTarget)
          }
          .foregroundStyle(Palette.text.color)
        }
      }
      .padding(.top, Spacing.xs)
    } label: {
      Text("More").frame(minHeight: minimumTouchTarget)
    }
    .font(.body)
  }
}
