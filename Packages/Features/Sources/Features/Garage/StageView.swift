import DesignSystem
import SwiftUI
import VehicleCore

struct StageView: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let snapshot: VehicleSnapshot

  /// Shared with vehicle setup, which ends exactly here.
  static func height(in page: CGFloat) -> CGFloat { min(max(page * 0.38, 200), 370) }

  var body: some View {
    CarStageView(
      type: snapshot.vehicle.bodyType, paint: snapshot.paint, dust: snapshot.visibleDust, headlights: model.lights.level,
      active: router.tab == .garage && router.sheet == nil, collapsesOnScroll: true
    )
    .id(snapshot.id)
    .transition(.opacity)
    .animation(Motion.move.animation(reduceMotion: reduceMotion), value: snapshot.id)
    // A new vehicle arrives with its headlights on. They go off once the garage has settled, because an animation
    // that starts with the first layout would move everything in it.
    .task {
      guard model.lights.level > 0 else { return }
      try? await Task.sleep(for: .seconds(Motion.count.duration))
      model.lights.turnOff()
    }
    .contentShape(.rect)
    .onTapGesture { router.sheet = .vehicle(snapshot.id) }
    .accessibilityElement()
    .accessibilityLabel(label)
    .accessibilityHint("Opens the vehicle details")
    .accessibilityAddTraits(.isButton)
    .accessibilityAction { router.sheet = .vehicle(snapshot.id) }
    .accessibilityAdjustableAction { direction in
      let vehicles = model.vehicles
      guard let index = vehicles.firstIndex(where: { $0.id == snapshot.id }) else { return }
      let next = index + (direction == .increment ? 1 : -1)
      if vehicles.indices.contains(next) { model.preferences.vehicleOnStage = vehicles[next].id }
    }
  }

  private var label: String {
    let vehicle = snapshot.vehicle
    let name = "\(vehicle.name), \(vehicle.bodyType.name)"
    let vehicles = model.vehicles
    guard vehicles.count > 1, let index = vehicles.firstIndex(where: { $0.id == vehicle.id }) else { return name }
    return String(localized: "\(name), vehicle \(index + 1) of \(vehicles.count)")
  }
}

struct VehicleOnStage: View {
  let snapshot: VehicleSnapshot

  var body: some View {
    VehicleStand(VehicleArt(snapshot.vehicle.bodyType, paint: snapshot.paint, dust: snapshot.visibleDust))
  }
}

extension VehicleSnapshot {
  var visibleDust: Double { max(0, dust - 0.33) / 0.67 * 0.12 }
}
