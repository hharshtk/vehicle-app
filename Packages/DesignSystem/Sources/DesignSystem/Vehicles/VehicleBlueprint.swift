import SwiftUI
import VehicleCore

/// The parts of one side view, on a 480 × 220 canvas with the ground at y = 205. It faces right.
///
/// Generic shapes on purpose: no maker's design, logo or badge.
struct VehicleBlueprint: Sendable {
  struct Wheel: Sendable {
    enum Style: Sendable { case alloy, rugged, van, spoked, scooter }
    let center: CGPoint
    let radius: CGFloat
    let style: Style

    init(_ x: CGFloat, _ radius: CGFloat, _ style: Style) {
      center = CGPoint(x: x, y: VehicleBlueprint.ground - radius)
      self.radius = radius
      self.style = style
    }
  }

  static let canvas = CGSize(width: 480, height: 220)
  static let ground: CGFloat = 205

  var behindWheels = Sketch()
  var inFrontOfWheels = Sketch()
  let wheels: [Wheel]
  let headlight: Path
  let taillight: Path
  /// What dust settles on, and what the squeegee wipes.
  let painted: Path
  var dustIsBehindWheels = false

  /// Left and right ends of the shadow on the ground.
  var shadow: ClosedRange<CGFloat> {
    let left = wheels.map { $0.center.x - $0.radius }.min() ?? 0
    let right = wheels.map { $0.center.x + $0.radius }.max() ?? Self.canvas.width
    return max(0, left - 34)...min(Self.canvas.width, right + 34)
  }

  static func of(_ body: BodyType) -> VehicleBlueprint {
    switch body {
    case .hatchback: hatchback
    case .sedan: sedan
    case .suv: suv
    case .pickup: pickup
    case .van: van
    case .motorcycle: motorcycle
    case .scooter: scooter
    }
  }
}
