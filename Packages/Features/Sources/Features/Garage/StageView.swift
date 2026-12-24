import DesignSystem
import Garage3D
import SwiftUI
import VehicleCore

struct StageView: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var control = StageControl()
  let snapshot: VehicleSnapshot

  /// Shared with vehicle setup, which ends exactly here.
  static func height(in page: CGFloat) -> CGFloat { min(max(page * 0.38, 200), 370) }

  private var is3D: Bool { ModelStage.canShow(snapshot.vehicle.bodyType) }

  var body: some View {
    VStack(spacing: 0) {
      stage.containerRelativeFrame(.vertical) { height, _ in Self.height(in: height) }
      if is3D {
        StageControls(vehicle: snapshot.vehicle, control: control) { router.sheet = .plate(snapshot.id) }
          .padding(.horizontal, Spacing.margin)
          .frame(maxWidth: 640)
          // The floor in front of the vehicle has room to spare.
          .padding(.top, -Spacing.m)
      }
    }
  }

  private var stage: some View {
    CarStageView(
      look: snapshot.look, headlights: model.lights.level, active: router.tab == .garage && router.sheet == nil, collapsesOnScroll: true,
      // A vehicle that was just added is already on stage.
      arrives: model.lights.level == 0, control: control, onTap: { router.sheet = .vehicle(snapshot.id) },
      onPlateTap: { router.sheet = .plate(snapshot.id) }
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
    .accessibilityElement()
    .accessibilityLabel(label)
    .accessibilityValue(is3D ? control.side.words : "")
    .accessibilityHint(hint)
    .accessibilityAddTraits(.isButton)
    .accessibilityIdentifier("Stage")
    .accessibilityAction { router.sheet = .vehicle(snapshot.id) }
    .accessibilityAdjustableAction { direction in
      let step = direction == .increment ? 1 : -1
      if is3D { control.turn(by: step) } else { showVehicle(step) }
    }
    .accessibilityActions {
      if is3D { moreActions }
    }
  }

  private var hint: LocalizedStringKey {
    is3D ? "Opens the vehicle details. Swipe up or down to turn the vehicle." : "Opens the vehicle details"
  }

  @ViewBuilder private var moreActions: some View {
    Button("Edit number plate") { router.sheet = .plate(snapshot.id) }
    Button("Reset the view") { control.reset() }
    if neighbour(1) != nil { Button("Next vehicle") { showVehicle(1) } }
    if neighbour(-1) != nil { Button("Previous vehicle") { showVehicle(-1) } }
  }

  private func neighbour(_ step: Int) -> VehicleSnapshot? {
    let vehicles = model.vehicles
    guard let index = vehicles.firstIndex(where: { $0.id == snapshot.id }), vehicles.indices.contains(index + step) else { return nil }
    return vehicles[index + step]
  }

  private func showVehicle(_ step: Int) {
    if let next = neighbour(step) { model.preferences.vehicleOnStage = next.id }
  }

  private var label: String {
    let vehicle = snapshot.vehicle
    var name = "\(vehicle.name), \(vehicle.bodyType.name)"
    if is3D, !vehicle.registration.isEmpty { name = String(localized: "\(name), number plate \(vehicle.registration)") }
    let vehicles = model.vehicles
    guard vehicles.count > 1, let index = vehicles.firstIndex(where: { $0.id == vehicle.id }) else { return name }
    return String(localized: "\(name), vehicle \(index + 1) of \(vehicles.count)")
  }
}

/// Turns the vehicle without a drag, and opens its number plate.
struct StageControls: View {
  let vehicle: Vehicle
  let control: StageControl
  let editPlate: () -> Void

  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    Group {
      if textSize.isAccessibilitySize {
        // Large words get a row of their own.
        VStack(spacing: 0) {
          HStack { turnLeft; Spacer(); turnRight }
          plate
        }
      } else {
        HStack(spacing: Spacing.xs) {
          turnLeft
          Spacer(minLength: 0)
          plate.lineLimit(1).truncationMode(.middle)
          Spacer(minLength: 0)
          turnRight
        }
      }
    }
    .labelStyle(.iconOnly)
    .font(.subheadline)
    .buttonStyle(.quiet(Palette.textSecondary))
  }

  private var turnLeft: some View {
    Button("Turn left", systemImage: "arrow.counterclockwise") { control.turn(by: -1) }
  }

  private var turnRight: some View {
    Button("Turn right", systemImage: "arrow.clockwise") { control.turn(by: 1) }
  }

  private var plate: some View {
    Button(action: editPlate) {
      Label {
        Text(vehicle.registration.isEmpty ? String(localized: "Add number plate") : vehicle.registration)
      } icon: {
        Image(systemName: vehicle.registration.isEmpty ? "plus" : "pencil")
      }
      .labelStyle(.titleAndIcon)
      .padding(.horizontal, Spacing.s)
    }
    .accessibilityLabel(vehicle.registration.isEmpty ? "Add number plate" : "Edit number plate")
    .accessibilityValue(vehicle.registration)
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

  var look: VehicleLook { VehicleLook(type: vehicle.bodyType, paint: paint, plate: vehicle.registration, dust: visibleDust) }
}

extension VehicleDraft {
  var look: VehicleLook { VehicleLook(type: bodyType, paint: paint, plate: registration) }
}

extension Orbit.Side {
  /// What VoiceOver says about the view.
  var words: String {
    switch self {
    case .front: String(localized: "Seen from the front")
    case .frontLeft: String(localized: "Seen from the front left")
    case .left: String(localized: "Seen from the left")
    case .rearLeft: String(localized: "Seen from the back left")
    case .rear: String(localized: "Seen from the back")
    case .rearRight: String(localized: "Seen from the back right")
    case .right: String(localized: "Seen from the right")
    case .frontRight: String(localized: "Seen from the front right")
    }
  }
}
