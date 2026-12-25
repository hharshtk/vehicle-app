import DesignSystem
import SwiftUI
import VehicleCore

/// Describes a new vehicle in one scene. The vehicle stays on stage, and only the panel below it changes.
struct VehicleSetupView: View {
  private enum Step: Int, CaseIterable { case type, paint, energy, details }

  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @ScaledMetric(relativeTo: .title2) private var panelHeight = 252.0
  @AccessibilityFocusState private var isTitleFocused: Bool
  @FocusState private var focus: DetailsStep.Field?
  @State private var draft: VehicleDraft?
  @State private var step = Step.type
  @State private var goesForward = true
  /// The panel has left and the vehicle is on its way to its place in the garage.
  @State private var isLeaving = false
  @State private var isChoosingBackup = false
  let isFirst: Bool

  var body: some View {
    ZStack {
      if let draft { content(draft) }
    }
    .onAppear {
      guard draft == nil else { return }
      draft = VehicleDraft(region: model.context.region, format: model.format)
      #if DEBUG
        // `-step 2` opens the third panel, for screenshots.
        step = Step(rawValue: UserDefaults.standard.integer(forKey: "step")) ?? .type
      #endif
    }
  }

  private func content(_ draft: VehicleDraft) -> some View {
    NavigationStack {
      GeometryReader { proxy in
        VStack(spacing: 0) {
          CarStageView(look: draft.look, headlights: model.lights.level, facesLeading: true)
            .id(draft.bodyType)
            .transition(.opacity)
            .animation(Motion.move.animation(reduceMotion: reduceMotion), value: draft.bodyType)
            .frame(height: stageHeight(proxy))
            .accessibilityElement()
            .accessibilityLabel(draft.suggestedName)
          if !isLeaving {
            panel(draft).transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
          }
        }
        .frame(maxHeight: .infinity, alignment: .top)
      }
      .background(Palette.canvas.color.ignoresSafeArea())
      .bottomBar {
        if !isLeaving { mainButton(draft).transition(.opacity) }
      }
      .toolbar { bar }
      .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
      .navigationBarTitleDisplayMode(.inline)
    }
    .interactiveDismissDisabled(step != .type)
    .restoresBackup(isChoosing: $isChoosingBackup)
  }

  private func stageHeight(_ proxy: GeometryProxy) -> CGFloat {
    let page = proxy.size.height
    // The insets count too: they hold the keyboard, which is on its way out.
    if isLeaving { return StagePlacement.height(in: page + proxy.safeAreaInsets.bottom - Self.tabBar) }
    // Typing needs the room more than the vehicle does.
    if step == .details { return min(max(page * 0.36, 96), 200) }
    return max(page - panelHeight, page * 0.34)
  }

  /// What the tab bar takes from the bottom once the garage is there.
  private static let tabBar: CGFloat = 83

  // MARK: Bars

  @ToolbarContentBuilder private var bar: some ToolbarContent {
    if step != .type, !isLeaving {
      ToolbarItem(placement: .topBarLeading) { Button("Back", systemImage: "chevron.backward") { move(to: step.rawValue - 1) } }
    } else if !isFirst, !isLeaving {
      CloseButton()
    }
    // On a new phone the vehicles come with the backup, so nobody has to describe one first.
    if isFirst, step == .type, !isLeaving {
      ToolbarItem(placement: .topBarTrailing) {
        Button("Restore") { isChoosingBackup = true }.accessibilityLabel("Restore a backup")
      }
    }
    // Stays until the end, only unseen. Without any item the bar would go, and the vehicle would jump up.
    ToolbarItem(placement: .principal) { progress.opacity(isLeaving ? 0 : 1).accessibilityHidden(isLeaving) }
  }

  private var progress: some View {
    HStack(spacing: Spacing.xxs) {
      ForEach(Step.allCases, id: \.self) { each in
        Capsule()
          .fill(each.rawValue <= step.rawValue ? Palette.textPrimary.color : Palette.textSecondary.color.opacity(0.3))
          .frame(width: 26, height: 4)
      }
    }
    .accessibilityElement()
    .accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
  }

  private func mainButton(_ draft: VehicleDraft) -> some View {
    Button(step == .details ? "Add to garage" : "Next") {
      if step == .details { Task { await finish(draft) } } else { move(to: step.rawValue + 1) }
    }
    .buttonStyle(.primary)
    .disabled(step == .details && !draft.isComplete)
  }

  // MARK: Panel

  private func panel(_ draft: VehicleDraft) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.m) {
        Text(title)
          .font(.title2.weight(.semibold))
          .accessibilityAddTraits(.isHeader)
          .accessibilityFocused($isTitleFocused)
        choices(draft)
      }
      .padding(.horizontal, Spacing.margin)
      .padding(.vertical, Spacing.s)
      .frame(maxWidth: 640)
      .frame(maxWidth: .infinity)
      .id(step)
      .transition(panelTransition)
    }
    .scrollBounceBehavior(.basedOnSize)
    .scrollDismissesKeyboard(.interactively)
    .clipped()
  }

  @ViewBuilder private func choices(_ draft: VehicleDraft) -> some View {
    @Bindable var draft = draft
    switch step {
    case .type: BodyTypePicker(selection: $draft.bodyType)
    case .paint: PaintPicker(selection: $draft.paint)
    case .energy:
      EnergyTiles(selection: Binding { draft.primary } set: { draft.choose($0) })
      Text("A second fuel can be added later, in Vehicle details.").font(.footnote).foregroundStyle(Palette.textSecondary.color)
    case .details: DetailsStep(draft: draft, focus: $focus)
    }
  }

  private var title: LocalizedStringKey {
    switch step {
    case .type: "What do you drive?"
    case .paint: "Which colour is it?"
    case .energy: "What does it run on?"
    case .details: "Tell us a little more"
    }
  }

  private var panelTransition: AnyTransition {
    guard !reduceMotion else { return .opacity }
    let side: CGFloat = goesForward ? 48 : -48
    return .asymmetric(insertion: .offset(x: side).combined(with: .opacity), removal: .offset(x: -side).combined(with: .opacity))
  }

  // MARK: Moving on

  private func move(to next: Int) {
    guard let next = Step(rawValue: next) else { return }
    goesForward = next.rawValue > step.rawValue
    withAnimation(Motion.move.animation(reduceMotion: reduceMotion)) { step = next }
    isTitleFocused = true
  }

  /// The headlights come on while the vehicle settles where the garage shows it. Then the garage takes over.
  private func finish(_ draft: VehicleDraft) async {
    guard !isLeaving, let vehicle = draft.vehicle(at: model.context.moment) else { return }
    focus = nil
    withAnimation(Motion.move.animation(reduceMotion: reduceMotion)) { isLeaving = true }
    model.lights.turnOn()
    try? await Task.sleep(for: .seconds(Motion.count.duration))
    model.preferences.vehicleOnStage = vehicle.id
    if await model.save([vehicle]) {
      dismiss()
    } else {
      model.lights.turnOff()
      withAnimation(Motion.move.animation(reduceMotion: reduceMotion)) { isLeaving = false }
    }
  }
}

/// All seven shapes at once. They are silver, so the only colour on screen is the vehicle on stage.
struct BodyTypePicker: View {
  @Binding var selection: BodyType

  var body: some View {
    ChoiceGrid {
      ForEach(BodyType.allCases, id: \.self) { type in
        Button { selection = type } label: { tile(type) }
          .buttonStyle(.plain)
          .accessibilityAddTraits(selection == type ? .isSelected : [])
      }
    }
    .haptic(.selection, trigger: selection)
  }

  private func tile(_ type: BodyType) -> some View {
    VStack(spacing: Spacing.xxs) {
      VehicleArt(type, paint: Paint.silver.rgb).padding(.horizontal, Spacing.xxs)
      Text(type.name).font(.footnote.weight(selection == type ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.7)
    }
    .padding(Spacing.xs)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .tile(isSelected: selection == type)
  }
}

struct PaintPicker: View {
  @Binding var selection: RGB

  private let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.xs), count: 5)

  var body: some View {
    LazyVGrid(columns: columns, spacing: Spacing.xs) {
      ForEach(Paint.allCases, id: \.self) { paint in
        Button { selection = paint.rgb } label: { swatch(paint) }
          .buttonStyle(.plain)
          .accessibilityLabel(paint.name)
          .accessibilityAddTraits(selection == paint.rgb ? .isSelected : [])
      }
      ColorPicker("Another colour", selection: custom, supportsOpacity: false)
        .labelsHidden()
        .frame(minWidth: minimumTouchTarget, minHeight: minimumTouchTarget)
    }
    .haptic(.selection, trigger: selection)
  }

  private func swatch(_ paint: Paint) -> some View {
    Circle()
      .fill(Color(paint.rgb))
      .strokeBorder(Palette.textSecondary.color.opacity(0.35), lineWidth: 1)
      .padding(5)
      .overlay { Circle().strokeBorder(Palette.textPrimary.color, lineWidth: 2).opacity(selection == paint.rgb ? 1 : 0) }
      .frame(width: minimumTouchTarget + Spacing.xxs, height: minimumTouchTarget + Spacing.xxs)
      .contentShape(.circle)
  }

  private var custom: Binding<Color> {
    Binding { Color(selection) } set: { color in
      let resolved = color.resolve(in: EnvironmentValues())
      selection = RGB(red: Double(resolved.red), green: Double(resolved.green), blue: Double(resolved.blue))
    }
  }
}

private struct EnergyTiles: View {
  @Binding var selection: EnergySource

  var body: some View {
    ChoiceGrid(columns: 3) {
      ForEach(EnergySource.allCases, id: \.self) { source in
        ChoiceTile(name: source.name, symbol: source.symbol, isSelected: selection == source) { selection = source }
      }
    }
    .haptic(.selection, trigger: selection)
  }
}

private struct DetailsStep: View {
  enum Field { case name, odometer, make, model, year }

  @Bindable var draft: VehicleDraft
  @FocusState.Binding var focus: Field?
  @State private var showsUnits = false
  @State private var showsMore = false

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.m) {
      HeroField(title: String(localized: "Odometer now"), text: $draft.odometer, unit: draft.distanceUnit.symbol)
        .focused($focus, equals: .odometer)
        .onTapGesture { focus = .odometer }
      Hairline()
      LabeledField("Name") {
        TextField("Name", text: $draft.name, prompt: Text(draft.suggestedName))
          .focused($focus, equals: .name)
          .textInputAutocapitalization(.words)
          .submitLabel(.next)
          .onSubmit { focus = .odometer }
      }
      Hairline()
      HStack(spacing: Spacing.xs) {
        Text(unitsLine).font(.subheadline).foregroundStyle(Palette.textSecondary.color)
        Spacer(minLength: 0)
        Button("Change") { showsUnits = true }.font(.subheadline.weight(.semibold)).buttonStyle(.quiet)
      }
      Hairline()
      DisclosureGroup(isExpanded: $showsMore) {
        VStack(alignment: .leading, spacing: Spacing.s) {
          LabeledField("Make") { TextField("Make", text: $draft.make, prompt: Text("Optional")).focused($focus, equals: .make) }
          Hairline()
          LabeledField("Model") { TextField("Model", text: $draft.model, prompt: Text("Optional")).focused($focus, equals: .model) }
          Hairline()
          LabeledField("Year") {
            TextField("Year", text: $draft.year, prompt: Text("Optional")).keyboardType(.numberPad).focused($focus, equals: .year)
          }
        }
        .padding(.top, Spacing.xs)
      } label: {
        Text("Make, model and year").frame(minHeight: minimumTouchTarget)
      }
      .font(.subheadline)
    }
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
