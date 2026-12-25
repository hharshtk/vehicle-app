import DesignSystem
import Garage3D
import SwiftUI
import VehicleCore

/// Where the vehicle stands in the garage: beside the figures and partly beyond the screen, or whole with the page to itself.
///
/// The stage always has the same size and is only scaled, so the vehicle can move without being drawn again.
struct StagePlacement {
  /// What the bars leave free.
  let page: CGSize
  /// What the screen has beyond the page on the trailing side, such as beside a phone on its side.
  let beyond: CGFloat
  /// With very large text the vehicle stands above the figures instead of beside them.
  let isStacked: Bool
  /// The drawing shows the vehicle from the side, so it fills more of its stage than the model does.
  let isDrawn: Bool
  /// A car runs off the edge of the screen. Half a scooter is hard to make out, so two wheels stay whole.
  let isTwoWheeler: Bool

  /// The height of the stage, which leaves room for the controls below it. Vehicle setup ends with this height.
  static func height(in page: CGFloat) -> CGFloat { max(page - 116, page * 0.7) }

  /// The widest the page's content gets.
  static let contentWidth: CGFloat = 640

  var size: CGSize { CGSize(width: page.width, height: Self.height(in: page.height)) }

  /// Half of the content is the vehicle's.
  var half: CGFloat { min(page.width, Self.contentWidth) / 2 }

  /// The room above the figures when stacked.
  var slot: CGFloat { half * 1.2 }

  /// How much of its large size the vehicle has beside the figures: on an upright phone enough to make a car wider than
  /// half the screen. Much above 1 the picture would turn soft.
  var scale: CGFloat {
    // The camera keeps the whole vehicle in view from every side, across this much of the stage.
    let reach = min(size.width, size.height * 1.9)
    return min(1.25, half * (isTwoWheeler ? 1.43 : isDrawn ? 1.86 : 2.16) / max(reach, 1))
  }

  /// From the middle of the figures to the middle of the vehicle, which stands a little below the middle of its stage.
  /// Sideways, a car's middle is just inside the edge of the screen, so a little more than half of the car shows.
  var offset: CGSize {
    let low = size.height * scale * 0.08
    let across = isTwoWheeler ? (isStacked ? 0 : half / 2) : page.width / 2 + beyond - half * 0.04
    return CGSize(width: across, height: isStacked ? (slot - size.height * scale) / 2 - low : -low)
  }
}

/// The vehicle and the light around it, in one of its two places. It belongs behind the figures.
struct StageView: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorScheme) private var scheme
  let snapshot: VehicleSnapshot
  let placement: StagePlacement
  /// Large, in the middle.
  let isForward: Bool
  let control: StageControl
  /// Waiting beside the page on screen. It is drawn, so that a swipe brings it in whole, but dark and still.
  let isBeside: Bool
  let explore: () -> Void
  let leave: () -> Void

  private var is3D: Bool { ModelStage.canShow(snapshot.vehicle.bodyType) }

  /// With several vehicles a sideways drag belongs to the page, which goes to the next one.
  private var touch: StageTouch { isForward ? .free : model.vehicles.count > 1 ? .tapOnly : .glance }

  var body: some View {
    let size = placement.size
    let offset = placement.offset
    stage
      .frame(width: size.width, height: size.height)
      .background {
        // Wider than the stage, so the light has faded out before it ends.
        StageBackdrop(StageColors(paint: snapshot.paint), floor: size.height * 0.28, spread: 0.944)
          .frame(width: size.width * 1.8)
          // Beside the figures it stays a hint, and in the dark it only just lifts the vehicle off the page.
          .opacity((isForward || placement.isStacked ? 1 : 0.7) * (scheme == .dark ? 0.5 : 1))
          .animation(Motion.count.animation(reduceMotion: reduceMotion), value: snapshot.paint)
      }
      .scaleEffect(isForward ? 1 : placement.scale, anchor: placement.isStacked ? .top : .center)
      // SwiftUI mirrors this by itself in a right-to-left layout.
      .offset(x: isForward ? 0 : offset.width, y: isForward ? 0 : offset.height)
  }

  private var stage: some View {
    CarStageView(
      look: snapshot.look, headlights: isBeside ? 0 : model.lights.level, active: router.tab == .garage && router.sheet == nil,
      hasBackdrop: false, touch: touch, facesLeading: true,
      // A vehicle that was just added is already on stage.
      arrives: !isBeside && model.lights.level == 0, staysDrawn: true, control: control, onTap: isForward ? nil : explore,
      onPlateTap: isForward ? { router.sheet = .plate(snapshot.id) } : nil
    )
    .accessibilityElement()
    .accessibilityHidden(isBeside)
    .accessibilityLabel(label)
    .accessibilityValue(is3D ? control.side.words : "")
    .accessibilityHint(hint)
    .accessibilityAddTraits(.isButton)
    .accessibilityIdentifier("Stage")
    .accessibilityAction { if isForward { openDetails() } else { explore() } }
    .accessibilityAction(.escape) { if isForward { leave() } }
    .accessibilityAdjustableAction { direction in
      let step = direction == .increment ? 1 : -1
      if is3D { control.turn(by: step) } else { showVehicle(step) }
    }
    .accessibilityActions {
      if !isForward { Button("Vehicle details", action: openDetails) }
      if is3D { moreActions }
    }
  }

  private func openDetails() { router.sheet = .vehicle(snapshot.id) }

  private var hint: LocalizedStringKey {
    switch (isForward, is3D) {
    case (true, true): "Opens the vehicle details. Swipe up or down to turn the vehicle."
    case (true, false): "Opens the vehicle details"
    case (false, true): "Shows the vehicle up close. Swipe up or down to turn it."
    case (false, false): "Shows the vehicle up close"
    }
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

/// Below the vehicle when it has the page to itself: turning it without a drag, its number plate and its details.
struct StageControls: View {
  @Environment(\.verticalSizeClass) private var height
  let vehicle: Vehicle
  let control: StageControl
  let editPlate: () -> Void
  let openDetails: () -> Void

  private var is3D: Bool { ModelStage.canShow(vehicle.bodyType) }

  var body: some View {
    let isLow = height == .compact
    VStack(spacing: 0) {
      HStack(spacing: Spacing.xs) {
        if is3D {
          Button("Turn left", systemImage: "arrow.counterclockwise") { control.turn(by: -1) }
          Spacer(minLength: 0)
          plate.lineLimit(1).truncationMode(.middle)
          if isLow { details }
          Spacer(minLength: 0)
          Button("Turn right", systemImage: "arrow.clockwise") { control.turn(by: 1) }
        }
      }
      if !isLow || !is3D { details }
    }
    .labelStyle(.iconOnly)
    .font(.subheadline)
    .buttonStyle(.quiet(Palette.textSecondary))
    // Like the system's own bars, it stops growing before it covers the vehicle.
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    .frame(maxWidth: isLow ? 600 : 420)
  }

  private var details: some View {
    Button(action: openDetails) { Text("Vehicle details").padding(.horizontal, Spacing.s) }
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
