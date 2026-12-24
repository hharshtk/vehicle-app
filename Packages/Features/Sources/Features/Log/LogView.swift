import DesignSystem
import SwiftUI
import VehicleCore

struct LogView: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  @State private var filter = LogFilter()
  /// `nil` until the first list is ready.
  @State private var months: [LogMonth]?

  private struct Request: Equatable {
    let filter: LogFilter
    let revision: Int
  }

  var body: some View {
    NavigationStack {
      Group {
        if model.garage.vehicles.allSatisfy(\.log.isEmpty) {
          empty
        } else if let months {
          list(months)
        } else {
          Color.clear
        }
      }
      .background(Palette.background.color)
      .navigationTitle("Log")
      .toolbarTitleDisplayMode(.inlineLarge)
      .searchable(text: $filter.search, prompt: "Station, shop or note")
      .toolbar { if model.vehicles.count > 1 { vehicleFilter } }
    }
    .task(id: Request(filter: filter, revision: model.revision)) {
      months = await Self.months(model.vehicles.map(\.analysis.history), filter)
    }
  }

  @concurrent
  private static func months(_ histories: [VehicleHistory], _ filter: LogFilter) async -> [LogMonth] {
    LogMonth.list(histories, filter: filter)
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
    .safeAreaBar(edge: .top) {
      // With one kind of entry, every filter would show the same list.
      if usedKinds.count > 1 { KindFilter(kinds: usedKinds, selection: $filter.kinds).padding(.vertical, Spacing.xs) }
    }
    .overlay {
      if months.isEmpty {
        if filter.search.isEmpty {
          ContentUnavailableView("Nothing in this filter", systemImage: "line.3.horizontal.decrease.circle")
        } else {
          ContentUnavailableView.search(text: filter.search)
        }
      }
    }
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
    Button { router.sheet = .detail(item) } label: {
      LogRow(item: item, showsVehicle: model.vehicles.count > 1 && filter.vehicleIDs.count != 1)
    }
    .buttonStyle(.plain)
    .zoomSource(ZoomID(tab: .log, item: item.id.uuidString))
    .plainRow()
    .swipeActions(edge: .trailing) {
      Button("Delete", systemImage: "trash", role: .destructive) { Task { await model.delete(item) } }.tint(Palette.critical.color)
      Button("Edit", systemImage: "pencil") { router.sheet = .edit(item) }.tint(Palette.textSecondary.color)
    }
  }

  /// Only kinds that are in the log, in the order of `CategoryStyle.all`.
  private var usedKinds: [EntryKind] {
    let used = Set(model.vehicles.flatMap(\.log).map(\.kind))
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
