import DesignSystem
import SwiftUI
import VehicleCore

/// Pumps or chargers nearby, opened from the garage.
struct NearbyStationsSheet: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router

  var body: some View {
    if let snapshot = model.current {
      let kind = StationKind(snapshot.vehicle.primaryEnergy)
      StationsScreen(title: kind.nearby) {
        StationsModel(kind, fuel: snapshot.fuel(for: kind), vehicle: snapshot.vehicle, garage: model)
      } actions: { stations in
        Button("Directions") { stations.openDirections() }.buttonStyle(.secondary)
        Button(kind.goThere) { router.sheet = .add(.fuel, at: stations.pick) }.buttonStyle(.primary)
      }
    }
  }
}

/// The same map and list, to choose where a fill-up was made.
struct StationPicker: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  let draft: FillDraft

  var body: some View {
    let kind = draft.stationKind
    StationsScreen(title: kind.choose, typedName: draft.station) { name in
      draft.station = name
      dismiss()
    } make: {
      StationsModel(
        kind, fuel: draft.fuel, vehicle: draft.vehicle.vehicle, current: draft.place, entry: (draft.entryID, draft.date), garage: model)
    } actions: { stations in
      Button(kind.use) {
        if let pick = stations.pick { draft.choose(pick) }
        dismiss()
      }
      .buttonStyle(.primary)
    }
  }
}

private struct StationsScreen<Actions: View>: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var typeSize
  @State private var stations: StationsModel?
  @State private var query = ""
  let title: String
  var typedName = ""
  /// Only where a name can be typed by hand.
  var useName: ((String) -> Void)?
  let make: () -> StationsModel
  @ViewBuilder let actions: (StationsModel) -> Actions

  init(
    title: String, typedName: String = "", useName: ((String) -> Void)? = nil, make: @escaping () -> StationsModel,
    @ViewBuilder actions: @escaping (StationsModel) -> Actions
  ) {
    (self.title, self.typedName, self.useName, self.make, self.actions) = (title, typedName, useName, make, actions)
  }

  var body: some View {
    NavigationStack {
      ZStack {
        Palette.canvas.color.ignoresSafeArea()
        if let stations { content(stations) }
      }
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar { CloseButton() }
      .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search for a place")
      .onSubmit(of: .search) { stations?.searchPlace(query) }
      .autocorrectionDisabled()
    }
    .task {
      let stations = stations ?? make()
      self.stations = stations
      await stations.followLocation()
    }
    .onDisappear { stations?.stop() }
  }

  private func content(_ stations: StationsModel) -> some View {
    GeometryReader { proxy in
      let isWide = proxy.size.width > proxy.size.height
      let layout = isWide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
      layout {
        StationMap(stations: stations)
          .frame(width: isWide ? proxy.size.width * 0.5 : nil, height: isWide ? nil : proxy.size.height * (typeSize.isAccessibilitySize ? 0.34 : 0.46))
        // The buttons have their own place under the list: the map keeps its size, and no row is ever behind them.
        VStack(spacing: 0) {
          StationList(stations: stations, typedName: typedName, useName: useName)
          if stations.selected != nil {
            HStack(spacing: Spacing.xs) { actions(stations) }
              .dynamicTypeSize(...DynamicTypeSize.accessibility1)
              .padding(.horizontal, Spacing.margin)
              .padding(.vertical, Spacing.s)
              .frame(maxWidth: 640)
              .frame(maxWidth: .infinity)
              .overlay(alignment: .top) { Hairline() }
              // Only the buttons fade. The list has its new height at once, so it can scroll to the right place.
              .transition(.opacity.animation(Motion.move.animation(reduceMotion: reduceMotion)))
          }
        }
      }
    }
    .haptic(.selection, trigger: stations.selections)
  }
}

private struct StationList: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.openURL) private var openURL
  @Environment(\.dynamicTypeSize) private var typeSize
  @State private var isNaming = false
  @State private var name = ""
  @State private var height: CGFloat = 0
  let stations: StationsModel
  let typedName: String
  let useName: ((String) -> Void)?

  var body: some View {
    ScrollViewReader { scroll in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          if let note = accessNote { locationNote(note) }
          if useName != nil { typeRow }
          switch stations.phase {
          case .ready: rows
          case .locating, .loading: placeholders
          case .start: message("map", String(localized: "Where are you looking?"), stations.kind.startText)
          case .empty: message(stations.kind.symbol, stations.kind.noneTitle, stations.kind.noneText)
          case .noSuchPlace(let query):
            message("magnifyingglass", StationKind.noSuchPlace(query), String(localized: "Check the spelling, or add the city."))
          case .offline:
            message("wifi.slash", StationKind.offlineTitle, String(localized: "The map needs a connection. Your entries do not."), retries: true)
          case .failed:
            message("exclamationmark.triangle", stations.kind.failedTitle, String(localized: "Apple Maps did not answer. Try again in a moment."), retries: true)
          }
        }
        .padding(.vertical, Spacing.xs)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
      }
      .scrollDismissesKeyboard(.immediately)
      .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
      // Keeps the chosen row in view: after a tap on its pin, when the buttons make the list shorter, and when the
      // pump of the last fill-up is chosen from the start.
      .task(id: Aim(id: stations.selectedID, height: height)) {
        guard let id = stations.selectedID else { return }
        try? await Task.sleep(for: .seconds(0.05))
        guard !Task.isCancelled else { return }
        withAnimation(Motion.move.animation(reduceMotion: reduceMotion)) { scroll.scrollTo(id, anchor: anchor) }
      }
    }
    .alert(stations.kind.typeName, isPresented: $isNaming) {
      TextField(stations.kind.typeName, text: $name).textInputAutocapitalization(.words)
      Button("Use this name") { useName?(name) }
      Button("Cancel", role: .cancel) {}
    }
  }

  /// A row that was tapped in the list stays where it is, as far as possible.
  private var anchor: UnitPoint? {
    guard stations.wasSelectedOnMap else { return nil }
    return typeSize.isAccessibilitySize ? .top : .center
  }

  private struct Aim: Equatable {
    let id: String?
    let height: CGFloat
  }

  // MARK: Pumps

  private var rows: some View {
    ForEach(stations.items) { item in
      let isSelected = item.id == stations.selectedID
      // One view for each pump, or scrolling to its ID would stop at the line above it.
      VStack(spacing: 0) {
        if item.id != stations.items.first?.id { Hairline().padding(.horizontal, Spacing.margin) }
        Button { stations.select(item.id, onMap: false) } label: { StationRow(item: item, isSelected: isSelected) }
          .buttonStyle(.plain)
          .accessibilityAddTraits(isSelected ? .isSelected : [])
      }
    }
  }

  private var placeholders: some View {
    ForEach(0..<4, id: \.self) { index in
      if index > 0 { Hairline().padding(.horizontal, Spacing.margin) }
      VStack(alignment: .leading, spacing: Spacing.xs) {
        RoundedRectangle(cornerRadius: Spacing.xxs).frame(width: index.isMultiple(of: 2) ? 170 : 130, height: 14)
        RoundedRectangle(cornerRadius: Spacing.xxs).frame(width: index.isMultiple(of: 2) ? 220 : 240, height: 10)
      }
      .foregroundStyle(Palette.raised.color)
      .padding(.horizontal, Spacing.margin)
      .padding(.vertical, Spacing.m)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(stations.kind.looking)
      .accessibilityHidden(index > 0)
    }
  }

  // MARK: Everything else

  /// For a pump that is not on the map. It stays above every state, so it always works.
  private var typeRow: some View {
    Button {
      name = typedName
      isNaming = true
    } label: {
      Label("Type a name instead", systemImage: "character.cursor.ibeam").font(.subheadline)
    }
    .buttonStyle(.quiet(Palette.textSecondary))
    .padding(.horizontal, Spacing.margin)
  }

  private var accessNote: LocalizedStringKey? {
    switch stations.access {
    case .refused: "The app cannot see your location."
    case .approximate: "Your location is approximate, so distances are too."
    case .unavailable: "Your location is not known right now."
    case .unknown, .exact: nil
    }
  }

  private func locationNote(_ note: LocalizedStringKey) -> some View {
    AdaptiveRow(spacing: Spacing.xs, alignment: .center) {
      Text(note).font(.footnote).foregroundStyle(Palette.textSecondary.color).frame(maxWidth: .infinity, alignment: .leading)
      if stations.access != .unavailable {
        Button("Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
          .font(.footnote.weight(.semibold))
          .buttonStyle(.quiet)
          .accessibilityHint("Opens the location setting of this app")
      }
    }
    .padding(.horizontal, Spacing.margin)
  }

  private func message(_ symbol: String, _ title: String, _ text: String, retries: Bool = false) -> some View {
    VStack(spacing: Spacing.xs) {
      Image(systemName: symbol).font(.title2).foregroundStyle(Palette.textSecondary.color).accessibilityHidden(true)
      Text(title).font(.headline).foregroundStyle(Palette.textPrimary.color)
      Text(text).font(.subheadline).foregroundStyle(Palette.textSecondary.color)
      if retries { Button("Try again") { stations.tryAgain() }.buttonStyle(.rowAction).padding(.top, Spacing.xxs) }
    }
    .multilineTextAlignment(.center)
    .padding(.horizontal, Spacing.xl)
    .padding(.vertical, Spacing.l)
    .frame(maxWidth: .infinity)
  }
}

private struct StationRow: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let item: StationsModel.Item
  let isSelected: Bool

  var body: some View {
    AdaptiveRow(spacing: Spacing.s, alignment: .firstTextBaseline) {
      VStack(alignment: .leading, spacing: 2) {
        Text(item.place.name).font(.body.weight(isSelected ? .semibold : .medium)).foregroundStyle(Palette.textPrimary.color).lineLimit(3)
        if !item.place.address.isEmpty {
          Text(item.place.address).font(.footnote).foregroundStyle(Palette.textSecondary.color).lineLimit(2)
        }
        if let price = item.lastPrice {
          Text(price).font(.footnote.weight(.medium)).foregroundStyle(Palette.textPrimary.color).padding(.top, 2)
            .accessibilityLabel("You paid \(price)")
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      if let distance = item.distance {
        Text(distance).font(.subheadline).foregroundStyle(Palette.textSecondary.color).fixedSize()
      }
    }
    .monospacedDigit()
    .multilineTextAlignment(.leading)
    .padding(.horizontal, Spacing.s)
    .padding(.vertical, Spacing.s)
    .frame(minHeight: minimumTouchTarget)
    .background(isSelected ? Palette.raised.color : .clear, in: .rect(cornerRadius: Radius.control))
    .overlay {
      RoundedRectangle(cornerRadius: Radius.control).strokeBorder(Palette.textPrimary.color, lineWidth: 1.5).opacity(isSelected ? 1 : 0)
    }
    .padding(.horizontal, Spacing.xs)
    .padding(.vertical, 2)
    .contentShape(.rect)
    .animation(Motion.tap.animation(reduceMotion: reduceMotion), value: isSelected)
    .accessibilityElement(children: .combine)
  }
}
