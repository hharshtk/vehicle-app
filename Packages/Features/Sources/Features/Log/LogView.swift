import DesignSystem
import SwiftUI
import VehicleCore

/// Two ways to read the same entries.
enum LogMode: CaseIterable {
  case journey, raw

  var name: LocalizedStringKey {
    switch self {
    case .journey: "Journey"
    case .raw: "Raw log"
    }
  }
}

struct LogView: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  #if DEBUG
    @State private var mode = LogView.modeFromLaunchArguments
  #else
    @State private var mode = LogMode.journey
  #endif
  @State private var filter = LogFilter()
  /// `nil` until the first list is ready.
  @State private var months: [LogMonth]?
  /// `nil` until the first one is ready.
  @State private var journey: ShownJourney?

  private struct Request: Equatable {
    let mode: LogMode
    /// The one on stage. Only the journey belongs to a single vehicle.
    let vehicle: UUID?
    let filter: LogFilter
    let revision: Int
  }

  private struct ShownJourney {
    let journey: Journey
    let vehicle: Vehicle
    let request: Request
  }

  private var request: Request {
    Request(mode: mode, vehicle: mode == .journey ? model.current?.id : nil, filter: filter, revision: model.revision)
  }

  var body: some View {
    let kinds = usedKinds
    NavigationStack {
      Group {
        if model.garage.vehicles.allSatisfy(\.log.isEmpty) {
          empty
        } else {
          ZStack {
            switch mode {
            case .journey: journeyPage.transition(.opacity)
            case .raw: rawPage.transition(.opacity)
            }
          }
          .animation(Motion.tap.animation(reduceMotion: reduceMotion), value: mode)
          .safeAreaBar(edge: .top) { bar(kinds) }
        }
      }
      .background(Palette.background.color)
      .navigationTitle("Log")
      .toolbarTitleDisplayMode(.inlineLarge)
      .searchable(text: $filter.search, prompt: "Station, shop or note")
      .searchToolbarBehavior(.minimize)
      .toolbar {
        if mode == .journey && kinds.count > 1 { kindMenu(kinds) }
        if model.vehicles.count > 1 {
          switch mode {
          case .journey: StageVehicleMenu()
          case .raw: vehicleFilter
          }
        }
      }
    }
    .task(id: request) { await update(request) }
    // A filter without a button could not be turned off again.
    .onChange(of: kinds) { filter.kinds.formIntersection(kinds) }
  }

  private func update(_ request: Request) async {
    switch request.mode {
    case .raw:
      let months = await Self.months(model.vehicles.map(\.analysis.history), request.filter)
      if !Task.isCancelled { self.months = months }
    case .journey:
      guard let analysis = model.current?.analysis else { return }
      let new = ShownJourney(journey: await Self.journey(analysis, request.filter, model.context.timeZone()), vehicle: analysis.history.vehicle, request: request)
      guard !Task.isCancelled else { return }
      // A new refill joins the line in front of the owner. Another vehicle or filter is simply another page.
      let isSamePage = journey.map { $0.request.vehicle == request.vehicle && $0.request.filter == request.filter } ?? false
      withAnimation(isSamePage && !reduceMotion ? Motion.move.animation(reduceMotion: false) : nil) { journey = new }
    }
  }

  @concurrent
  private static func months(_ histories: [VehicleHistory], _ filter: LogFilter) async -> [LogMonth] {
    LogMonth.list(histories, filter: filter)
  }

  @concurrent
  private static func journey(_ analysis: VehicleAnalysis, _ filter: LogFilter, _ timeZone: TimeZone) async -> Journey {
    // The vehicle is chosen in the title, not by the filter of the raw log.
    Journey(analysis, filter: LogFilter(kinds: filter.kinds, search: filter.search), timeZone: timeZone)
  }

  // MARK: Pages

  @ViewBuilder private var journeyPage: some View {
    if let current = model.current, current.log.isEmpty {
      ContentUnavailableView {
        Label("No entries for \(current.vehicle.name) yet", systemImage: "point.bottomleft.forward.to.point.topright.scurvepath")
      } description: {
        Text("Its journey starts with the first fill-up.").foregroundStyle(Palette.textSecondary.color)
      } actions: {
        Button("Add first entry") { router.sheet = .add(.fuel) }.buttonStyle(.primary).fixedSize()
      }
    } else if let journey {
      JourneyView(
        journey: journey.journey, vehicle: journey.vehicle,
        isSearching: !journey.request.filter.search.trimmingCharacters(in: .whitespaces).isEmpty
      )
        // Another vehicle starts at the top again.
        .id(journey.vehicle.id)
        .overlay { if journey.journey.rows.isEmpty { nothingFound } }
    } else {
      Color.clear
    }
  }

  @ViewBuilder private var rawPage: some View {
    if let months { list(months) } else { Color.clear }
  }

  private var empty: some View {
    ContentUnavailableView {
      Label("Your log starts here", systemImage: "list.bullet.rectangle.portrait")
    } description: {
      Text("Fill-ups, services and other costs appear here, month by month.").foregroundStyle(Palette.textSecondary.color)
    } actions: {
      Button("Add first entry") { router.sheet = .add(.fuel) }.buttonStyle(.primary).fixedSize()
    }
  }

  @ViewBuilder private var nothingFound: some View {
    if filter.search.isEmpty {
      ContentUnavailableView("Nothing in this filter", systemImage: "line.3.horizontal.decrease.circle")
    } else {
      ContentUnavailableView.search(text: filter.search)
    }
  }

  private func bar(_ kinds: [EntryKind]) -> some View {
    VStack(spacing: Spacing.xs) {
      Picker("View", selection: $mode) {
        ForEach(LogMode.allCases, id: \.self) { Text($0.name) }
      }
      .pickerStyle(.segmented)
      .padding(.horizontal, Spacing.margin)
      .haptic(.selection, trigger: mode)
      // With one kind of entry, every filter would show the same list. The journey has a menu, and shows these only to turn
      // a filter off again.
      if kinds.count > 1 && (mode == .raw || !filter.kinds.isEmpty) { KindFilter(kinds: kinds, selection: $filter.kinds) }
    }
    .padding(.vertical, mode == .raw || !filter.kinds.isEmpty ? Spacing.xs : Spacing.xxs)
  }

  private func kindMenu(_ kinds: [EntryKind]) -> some ToolbarContent {
    ToolbarItem(placement: .topBarTrailing) {
      Menu("Filter", systemImage: "line.3.horizontal.decrease") {
        Picker("Filter", selection: Binding { filter.kinds.first } set: { choice in
          withAnimation(Motion.move.animation(reduceMotion: reduceMotion)) { filter.kinds = choice.map { [$0] } ?? [] }
        }) {
          Text("All").tag(EntryKind?.none)
          ForEach(kinds, id: \.self) { kind in
            let style = model.style(kind)
            Label { Text(style.name) } icon: { Image(systemName: style.symbol) }.tag(Optional(kind))
          }
        }
      }
    }
  }

  // MARK: Raw log

  private func list(_ months: [LogMonth]) -> some View {
    List {
      ForEach(months) { month in
        Section {
          ForEach(month.items) { item in row(item) }
        } header: {
          header(month)
        }
      }
    }
    .listStyle(.plain)
    .garageForm()
    .overlay { if months.isEmpty { nothingFound } }
  }

  private func header(_ month: LogMonth) -> some View {
    AdaptiveRow(spacing: Spacing.xxs, alignment: .firstTextBaseline) {
      Text(model.format.month(month.start)).font(.title3.weight(.semibold)).foregroundStyle(Palette.textPrimary.color)
      Spacer(minLength: 0)
      if !month.totals.all.isEmpty {
        Text(model.format.money(month.totals, main: model.current?.vehicle.currency ?? "USD"))
          .font(.body.weight(.medium))
          .foregroundStyle(Palette.textSecondary.color)
          .monospacedDigit()
      }
    }
    .textCase(nil)
    .padding(.vertical, Spacing.xxs)
    .listRowInsets(.horizontal, Spacing.margin)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isHeader)
  }

  private func row(_ item: LogItem) -> some View {
    EntryButton(item: item, leavesAtOnce: true) { LogRow(item: item, showsVehicle: model.vehicles.count > 1 && filter.vehicleIDs.count != 1) }.plainRow()
  }

  /// Only kinds that this page can show, in the order of `CategoryStyle.all`.
  private var usedKinds: [EntryKind] {
    let vehicles = mode == .journey ? model.current.map { [$0] } ?? [] : model.vehicles
    let used = Set(vehicles.flatMap(\.log).map(\.kind))
    let known: [EntryKind] =
      [.energy]
      + [.service, .repair, .cleaning, .insurance, .tax, .accessories, .tolls, .parking, .fines].map(EntryKind.expense)
      + model.contents.categories.map { .expense(.custom($0.id)) } + [.reading]
    return known.filter(used.contains)
  }

  private var vehicleFilter: some ToolbarContent {
    ToolbarItem(placement: .topBarTrailing) {
      Menu("Vehicles", systemImage: "line.3.horizontal.decrease") {
        Picker("Vehicles", selection: Binding { filter.vehicleIDs.first } set: { filter.vehicleIDs = $0.map { [$0] } ?? [] }) {
          Text("All vehicles").tag(UUID?.none)
          ForEach(model.vehicles) { Text($0.vehicle.name).tag(Optional($0.id)) }
        }
      }
    }
  }
}

private struct KindFilter: View {
  @Environment(GarageModel.self) private var model
  let kinds: [EntryKind]
  @Binding var selection: Set<EntryKind>

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: Spacing.xs) {
        Button("All") { selection = [] }.buttonStyle(.chip(isSelected: selection.isEmpty))
        ForEach(kinds, id: \.self) { kind in
          let style = model.style(kind)
          Button { selection = selection == [kind] ? [] : [kind] } label: {
            Label { Text(style.name) } icon: { Image(systemName: style.symbol) }
          }
          .buttonStyle(.chip(isSelected: selection == [kind]))
        }
      }
      .padding(.horizontal, Spacing.margin)
    }
    .scrollIndicators(.hidden)
    .haptic(.selection, trigger: selection)
  }
}

extension GarageModel {
  func delete(_ item: LogItem) async {
    let text: String =
      switch item {
      case .energy(let entry): entry.source == .electric ? String(localized: "Charge deleted") : String(localized: "Fill-up deleted")
      case .expense: String(localized: "Entry deleted")
      case .reading: String(localized: "Reading deleted")
      }
    // A paid period of a recurring payment opens again when its expense goes.
    let payments = contents.paymentRecords.filter { $0.expenseID == item.id }
    await delete(item.records + payments, notice: text)
  }
}
