import DesignSystem
import SwiftUI

struct MainTabs: View {
  @Environment(GarageModel.self) private var model
  @State private var router = Router()
  @Namespace private var zoom

  var body: some View {
    TabView(selection: Binding { router.tab } set: { router.select($0) }) {
      Tab("Garage", systemImage: "car.fill", value: AppTab.garage) { GarageView().tint(Palette.textPrimary.color) }
      Tab("Log", systemImage: "list.bullet.rectangle.portrait.fill", value: AppTab.log) { LogView().tint(Palette.textPrimary.color) }
      Tab("Stats", systemImage: "chart.xyaxis.line", value: AppTab.stats) { StatsView().tint(Palette.textPrimary.color) }
      Tab("Due", systemImage: "calendar.badge.clock", value: AppTab.due) { DueView().tint(Palette.textPrimary.color) }
        .badge(model.garage.due.filter { $0.urgency == .overdue }.count)
      Tab("Add", systemImage: "plus", value: AppTab.add, role: addRole) { Color.clear }
    }
    .tint(Palette.data.color)
    .overlay(alignment: .bottom) { NoticeView().padding(.bottom, 72) }
    .sheet(item: $router.sheet) { sheet in
      SheetContent(sheet: sheet)
        .environment(router)
        .environment(\.zoomNamespace, zoom)
        .tint(Palette.textPrimary.color)
        #if DEBUG
          .modifier(DebugScroll())
        #endif
    }
    .haptic(model.haptic)
    .environment(router)
    .environment(\.zoomNamespace, zoom)
    .onChange(of: model.opened == nil, initial: true) { openDestination() }
    #if DEBUG
      .onAppear { router.openFromLaunchArguments(model) }
    #endif
  }

  /// Follows a tapped notification.
  private func openDestination() {
    guard let opened = model.opened else { return }
    model.opened = nil
    router.tab = .due
    if case .done(let plan) = opened { router.sheet = .upkeep(.done(plan)) }
  }

  /// Sets the button apart from the tabs. iOS 27 has a role for it; iOS 26 only for Search, which looks the same.
  private var addRole: TabRole {
    if #available(iOS 27.0, *) { .prominent } else { .search }
  }
}

private struct SheetContent: View {
  @Environment(Router.self) private var router
  let sheet: Router.Sheet

  var body: some View {
    switch sheet {
    case .add(let kind, let pick): AddSheet(kind: kind, at: pick)
    case .stations: NearbyStationsSheet()
    case .edit(let item): EditSheet(item: item)
    case .upkeep(let form): UpkeepFormView(form: form)
    case .detail(let item):
      EntryDetailView(item: item) { router.sheet = .edit(item) }.zooms(from: ZoomID(tab: router.tab, item: item.id.uuidString))
    case .newVehicle: VehicleSetupView(isFirst: false)
    case .vehicle(let id): VehicleDetailView(vehicleID: id)
    case .loan(let id): LoanSheet(loanID: id)
    case .plate(let id): PlateSheet(vehicleID: id)
    case .settings: SettingsView()
    }
  }
}

/// "Fill-up saved", or "Fill-up deleted" with Undo.
private struct NoticeView: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    ZStack {
      if let notice = model.notice {
        HStack(spacing: Spacing.m) {
          Text(notice.text).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.text.color)
          if notice.undo != nil {
            Button("Undo") { Task { await model.undo(notice) } }
              .font(.subheadline.weight(.semibold))
              .buttonStyle(.quiet)
          }
        }
        .padding(.horizontal, Spacing.l)
        .frame(minHeight: minimumTouchTarget)
        .glassEffect(.regular, in: .capsule)
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
      }
    }
    .padding(.horizontal, Spacing.m)
    .animation(Motion.move.animation(reduceMotion: reduceMotion), value: model.notice)
  }
}
