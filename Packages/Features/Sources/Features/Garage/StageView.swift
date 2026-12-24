import DesignSystem
import SwiftUI
import VehicleCore

/// The garage wall and floor with one vehicle at a time. Swipe to roll to the next one.
struct StageView: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// 1.5 is halfway between the second and the third vehicle.
  @State private var page = 0.0
  let vehicles: [VehicleSnapshot]

  var body: some View {
    GeometryReader { geometry in
      let layout = StageLayout(size: geometry.size)
      ZStack(alignment: .bottom) {
        wall(layout)
        ScrollView(.horizontal) {
          LazyHStack(spacing: 0) {
            ForEach(vehicles) { snapshot in
              VehicleOnStage(snapshot: snapshot)
                .frame(width: layout.vehicleWidth)
                .padding(.bottom, layout.gap)
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .bottom)
                .contentShape(.rect)
                .onTapGesture { router.sheet = .vehicle(snapshot.id) }
            }
          }
          .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollDisabled(vehicles.count < 2)
        .scrollPosition(id: Binding { model.current?.id } set: { if let id = $0 { model.preferences.vehicleOnStage = id } })
        .onScrollGeometryChange(for: Double.self) { $0.contentOffset.x / max($0.containerSize.width, 1) } action: { page = $1 }
        if vehicles.count > 1 { PageDots(count: vehicles.count, page: page).padding(.bottom, Spacing.s) }
      }
    }
    .accessibilityElement()
    .accessibilityLabel(label)
    .accessibilityHint("Opens the vehicle details")
    .accessibilityAddTraits(.isButton)
    .accessibilityAction { if let id = model.current?.id { router.sheet = .vehicle(id) } }
    .accessibilityAdjustableAction { direction in step(direction == .increment ? 1 : -1) }
  }

  private var label: String {
    guard let vehicle = model.current?.vehicle, let index = vehicles.firstIndex(where: { $0.id == vehicle.id }) else { return "" }
    let name = "\(vehicle.name), \(vehicle.bodyType.name)"
    return vehicles.count == 1 ? name : String(localized: "\(name), vehicle \(index + 1) of \(vehicles.count)")
  }

  private func step(_ change: Int) {
    guard let index = vehicles.firstIndex(where: { $0.id == model.current?.id }), vehicles.indices.contains(index + change) else { return }
    model.preferences.vehicleOnStage = vehicles[index + change].id
  }

  @ViewBuilder private func wall(_ layout: StageLayout) -> some View {
    let position = min(max(page, 0), Double(max(vehicles.count - 1, 0)))
    let from = Int(position)
    let to = min(from + 1, vehicles.count - 1)
    if vehicles.indices.contains(to) {
      StageBackdrop(vehicles[from].stage, to: vehicles[to].stage, share: position - Double(from), floor: layout.floor)
    }
  }
}

struct StageLayout {
  let floor: CGFloat
  let vehicleWidth: CGFloat
  /// Between the drawing and the bottom of the stage, so the wheels stand a third of the way down the floor.
  let gap: CGFloat

  init(size: CGSize, floorShare: CGFloat = 0.23) {
    floor = size.height * floorShare
    vehicleWidth = min(size.width * 0.94, 480, size.height * 1.3)
    let art = vehicleWidth / VehicleArt.aspectRatio
    gap = max(0, floor * 0.62 - art * (1 - VehicleArt.groundLine))
  }
}

struct VehicleOnStage: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let snapshot: VehicleSnapshot

  var body: some View {
    VehicleStand(
      VehicleArt(
        snapshot.vehicle.bodyType, paint: snapshot.paint, dust: snapshot.visibleDust, rollsWithScroll: !reduceMotion))
  }
}

extension VehicleSnapshot {
  /// Dust starts to show after the first third of the time between washes.
  var visibleDust: Double { max(0, dust - 0.33) / 0.67 * 0.85 }
}

private struct PageDots: View {
  let count: Int
  let page: Double

  var body: some View {
    HStack(spacing: Spacing.xs) {
      ForEach(0..<count, id: \.self) { index in
        let nearness = max(0, 1 - abs(page - Double(index)))
        Capsule().fill(Palette.text.color.opacity(0.3 + 0.6 * nearness)).frame(width: 7 + 11 * nearness, height: 7)
      }
    }
    .accessibilityHidden(true)
  }
}
