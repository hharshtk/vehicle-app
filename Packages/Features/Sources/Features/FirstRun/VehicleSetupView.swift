import DesignSystem
import SwiftUI
import VehicleCore

/// Describes a new vehicle in two short steps. The vehicle on screen changes with every choice.
struct VehicleSetupView: View {
  private enum Step { case look, details }

  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var draft: VehicleDraft?
  @State private var step = Step.look
  @State private var isSaving = false
  let isFirst: Bool

  var body: some View {
    ZStack {
      if let draft { content(draft) }
    }
    .onAppear { if draft == nil { draft = VehicleDraft(region: model.context.region, format: model.format) } }
  }

  private func content(_ draft: VehicleDraft) -> some View {
    let colors = StageColors(paint: draft.paint)
    return NavigationStack {
      VStack(spacing: 0) {
        SetupStage(draft: draft, title: step == .look ? "What do you drive?" : nil)
          .frame(maxHeight: step == .look ? .infinity : 170)
        Group {
          switch step {
          case .look: LookStep(draft: draft)
          case .details: DetailsStep(draft: draft)
          }
        }
        .frame(maxHeight: step == .details ? .infinity : nil)
        .background(Palette.background.color)
      }
      .background(alignment: .top) { colors.wall.color.ignoresSafeArea() }
      .animation(Motion.move.animation(reduceMotion: reduceMotion), value: step)
      .animation(Motion.move.animation(reduceMotion: reduceMotion), value: draft.paint)
      .bottomBar {
        switch step {
        case .look: Button("Next") { step = .details }.buttonStyle(.primary)
        case .details:
          Button("Add to garage") { Task { await save(draft) } }
            .buttonStyle(.primary).disabled(!draft.isComplete || isSaving)
        }
      }
      .toolbar {
        if step == .details {
          ToolbarItem(placement: .topBarLeading) { Button("Back", systemImage: "chevron.backward") { step = .look } }
        } else if !isFirst {
          CloseButton()
        }
      }
      .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
      .navigationTitle(step == .details ? "Tell us a little more" : "")
      .navigationBarTitleDisplayMode(.inline)
    }
    .accent(Accent.color(forPaint: draft.paint))
    .interactiveDismissDisabled(step == .details)
  }

  private func save(_ draft: VehicleDraft) async {
    guard let vehicle = draft.vehicle(at: model.context.moment) else { return }
    isSaving = true
    model.preferences.vehicleOnStage = vehicle.id
    if await model.save([vehicle]) { dismiss() }
    isSaving = false
  }
}

/// The vehicle being described. A new shape drives in as the old one drives off.
private struct SetupStage: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let draft: VehicleDraft
  let title: LocalizedStringKey?

  var body: some View {
    GeometryReader { geometry in
      let layout = StageLayout(size: geometry.size, floorShare: 0.27)
      ZStack(alignment: .bottom) {
        StageBackdrop(StageColors(paint: draft.paint), floor: layout.floor)
        ForEach(BodyType.allCases, id: \.self) { type in
          if type == draft.bodyType {
            VehicleStand(VehicleArt(type, paint: draft.paint))
              .frame(width: layout.vehicleWidth)
              .transition(reduceMotion ? .opacity : .drive)
          }
        }
        .padding(.bottom, layout.gap)
      }
      .animation(Motion.move.animation(reduceMotion: reduceMotion), value: draft.bodyType)
      .accessibilityElement()
      .accessibilityLabel(draft.suggestedName)
      .overlay(alignment: .top) {
        if let title {
          Text(title)
            .font(.largeTitle.bold())
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, Spacing.m)
            .accessibilityAddTraits(.isHeader)
        }
      }
    }
    .clipped()
  }
}

extension AnyTransition {
  /// Rolls in from the back and out at the front, because every vehicle faces right.
  static var drive: AnyTransition {
    .asymmetric(
      insertion: .offset(x: -520).combined(with: .opacity), removal: .offset(x: 520).combined(with: .opacity))
  }
}

private struct LookStep: View {
  @Bindable var draft: VehicleDraft

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.m) {
      BodyTypePicker(selection: $draft.bodyType, paint: draft.paint)
      PaintPicker(selection: $draft.paint)
    }
    .padding(.vertical, Spacing.m)
  }
}

struct BodyTypePicker: View {
  @Environment(\.accent) private var accent
  @ScaledMetric(relativeTo: .footnote) private var width = 104.0
  @Binding var selection: BodyType
  let paint: RGB

  var body: some View {
    ScrollViewReader { reader in
      ScrollView(.horizontal) {
        HStack(spacing: Spacing.xs) {
          ForEach(BodyType.allCases, id: \.self) { type in
            Button { selection = type } label: { tile(type) }
              .buttonStyle(.plain)
              .accessibilityAddTraits(selection == type ? .isSelected : [])
              .id(type)
          }
        }
        .padding(.horizontal, Spacing.m)
      }
      .scrollIndicators(.hidden)
      .onAppear { reader.scrollTo(selection) }
    }
    .haptic(.selection, trigger: selection)
  }

  private func tile(_ type: BodyType) -> some View {
    VStack(spacing: Spacing.xxs) {
      VehicleArt(type, paint: paint).frame(width: width - Spacing.m)
      Text(type.name).font(.footnote.weight(selection == type ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.7)
    }
    .padding(Spacing.xs)
    .frame(width: width)
    .background(Palette.card.color, in: .rect(cornerRadius: Radius.control))
    .overlay {
      RoundedRectangle(cornerRadius: Radius.control).strokeBorder(accent, lineWidth: 2.5).opacity(selection == type ? 1 : 0)
    }
    .contentShape(.rect)
  }
}

struct PaintPicker: View {
  @Environment(\.accent) private var accent
  @Binding var selection: RGB

  var body: some View {
    ScrollViewReader { reader in
      ScrollView(.horizontal) {
        HStack(spacing: Spacing.xs) {
          ForEach(Paint.allCases, id: \.self) { paint in
            Button { selection = paint.rgb } label: { swatch(paint) }
              .buttonStyle(.plain)
              .accessibilityLabel(paint.name)
              .accessibilityAddTraits(selection == paint.rgb ? .isSelected : [])
              .id(paint)
          }
          ColorPicker("Another colour", selection: custom, supportsOpacity: false)
            .labelsHidden()
            .frame(width: minimumTouchTarget, height: minimumTouchTarget)
        }
        .padding(.horizontal, Spacing.m)
      }
      .scrollIndicators(.hidden)
      .onAppear { reader.scrollTo(Paint.allCases.first { $0.rgb == selection }) }
    }
    .haptic(.selection, trigger: selection)
  }

  private func swatch(_ paint: Paint) -> some View {
    Circle()
      .fill(Color(paint.rgb))
      .strokeBorder(Palette.secondaryText.color.opacity(0.35), lineWidth: 1)
      .padding(5)
      .overlay { Circle().strokeBorder(accent, lineWidth: 2.5).opacity(selection == paint.rgb ? 1 : 0) }
      .frame(width: minimumTouchTarget, height: minimumTouchTarget)
      .contentShape(.circle)
  }

  private var custom: Binding<Color> {
    Binding { Color(selection) } set: { color in
      let resolved = color.resolve(in: EnvironmentValues())
      selection = RGB(red: Double(resolved.red), green: Double(resolved.green), blue: Double(resolved.blue))
    }
  }
}

private struct DetailsStep: View {
  @Environment(GarageModel.self) private var model
  @Bindable var draft: VehicleDraft
  @FocusState private var focus: Field?
  @State private var showsUnits = false
  @State private var showsMore = false

  private enum Field { case name, odometer, make, model, year }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.m) {
        Card {
          VStack(alignment: .leading, spacing: Spacing.m) {
            NumberField(
              title: String(localized: "Odometer now"), text: $draft.odometer, unit: draft.distanceUnit.symbol, font: .heroNumber
            )
            .focused($focus, equals: .odometer)
            .onTapGesture { focus = .odometer }
            Divider()
            LabeledField("Name") {
              TextField("Name", text: $draft.name, prompt: Text(draft.suggestedName))
                .focused($focus, equals: .name)
                .textInputAutocapitalization(.words)
                .submitLabel(.next)
                .onSubmit { focus = .odometer }
            }
          }
        }
        EnergyPicker(title: "It runs on", selection: Binding { draft.primary } set: { draft.choose($0) })
        HStack(spacing: Spacing.xs) {
          Text(unitsLine).font(.subheadline).foregroundStyle(Palette.secondaryText.color)
          Spacer(minLength: 0)
          Button("Change") { showsUnits = true }.font(.subheadline.weight(.semibold)).buttonStyle(.quiet)
        }
        DisclosureGroup(isExpanded: $showsMore) {
          Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
              LabeledField("Make") { TextField("Make", text: $draft.make, prompt: Text("Optional")).focused($focus, equals: .make) }
              Divider()
              LabeledField("Model") { TextField("Model", text: $draft.model, prompt: Text("Optional")).focused($focus, equals: .model) }
              Divider()
              LabeledField("Year") {
                TextField("Year", text: $draft.year, prompt: Text("Optional")).keyboardType(.numberPad).focused($focus, equals: .year)
              }
            }
          }
          .padding(.top, Spacing.xs)
        } label: {
          Text("Make, model and year").frame(minHeight: minimumTouchTarget)
        }
        .font(.subheadline)
      }
      .padding(Spacing.m)
    }
    .scrollDismissesKeyboard(.interactively)
    .onAppear { focus = .odometer }
    .sheet(isPresented: $showsUnits) { UnitsSheet(draft: draft) }
  }

  private var unitsLine: String {
    [draft.distanceUnit.name, draft.unit(for: draft.primary).name, draft.economyUnit.name, draft.currency.rawValue]
      .joined(separator: " · ")
  }
}

/// A small label above a text field.
struct LabeledField<Field: View>: View {
  private let title: LocalizedStringKey
  private let field: Field

  init(_ title: LocalizedStringKey, @ViewBuilder field: () -> Field) {
    self.title = title
    self.field = field()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.xxs) {
      Text(title).font(.footnote).foregroundStyle(Palette.secondaryText.color).accessibilityHidden(true)
      field.font(.body)
    }
  }
}

struct EnergyPicker: View {
  let title: LocalizedStringKey
  var sources = EnergySource.allCases
  @Binding var selection: EnergySource

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.xs) {
      Text(title).font(.footnote).foregroundStyle(Palette.secondaryText.color)
      ScrollView(.horizontal) {
        HStack(spacing: Spacing.xs) {
          ForEach(sources, id: \.self) { source in
            Button { selection = source } label: { Label(source.name, systemImage: source.symbol) }
              .buttonStyle(.chip(isSelected: selection == source))
          }
        }
      }
      .scrollIndicators(.hidden)
      .scrollClipDisabled()
    }
    .haptic(.selection, trigger: selection)
  }
}

/// Units and currency on one page.
struct UnitsSheet: View {
  @Environment(\.dismiss) private var dismiss
  @Bindable var draft: VehicleDraft

  var body: some View {
    NavigationStack {
      GarageForm { UnitRows(draft: draft) }
        .navigationTitle("Units and currency")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }
    .presentationDetents([.medium, .large])
  }
}

struct UnitRows: View {
  @Environment(GarageModel.self) private var model
  @Bindable var draft: VehicleDraft

  var body: some View {
    Picker("Distance", selection: $draft.distanceUnit) {
      ForEach(DistanceUnit.allCases, id: \.self) { Text($0.name) }
    }
    if draft.primary.dimension == .volume || draft.second?.dimension == .volume {
      Picker("Fuel", selection: $draft.volumeUnit) {
        ForEach([QuantityUnit.liters, .usGallons, .ukGallons], id: \.self) { Text($0.name) }
      }
    }
    Picker("Mileage", selection: $draft.economyUnit) {
      ForEach(draft.economyUnits, id: \.self) { Text($0.name) }
    }
    NavigationLink {
      CurrencyList(selection: $draft.currency)
    } label: {
      LabeledContent("Currency", value: currencyName(draft.currency))
    }
  }

  private func currencyName(_ currency: Currency) -> String {
    model.context.locale.localizedString(forCurrencyCode: currency.rawValue) ?? currency.rawValue
  }
}

struct CurrencyList: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Binding var selection: Currency
  @State private var search = ""

  var body: some View {
    let locale = model.context.locale
    let all = Locale.commonISOCurrencyCodes
      .map { (code: $0, name: locale.localizedString(forCurrencyCode: $0) ?? $0) }
      .filter { search.isEmpty || $0.name.localizedStandardContains(search) || $0.code.localizedStandardContains(search) }
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    List(all, id: \.code) { currency in
      Button {
        selection = Currency(currency.code)
        dismiss()
      } label: {
        HStack {
          Text(currency.name).foregroundStyle(Palette.text.color)
          Spacer()
          Text(currency.code).foregroundStyle(Palette.secondaryText.color)
          if selection.rawValue == currency.code { Image(systemName: "checkmark").foregroundStyle(.tint) }
        }
      }
      .accessibilityAddTraits(selection.rawValue == currency.code ? .isSelected : [])
      .listRowBackground(Palette.card.color)
    }
    .garageForm()
    .searchable(text: $search)
    .navigationTitle("Currency")
    .navigationBarTitleDisplayMode(.inline)
  }
}
