import SwiftUI

/// Neutral reflectors. Lift the light behind dark paint and deepen it behind light paint.
public struct StageColors: Hashable, Sendable {
  public let wall: ThemeColor
  public let floor: ThemeColor

  public init(paint: RGB) {
    let level = paint.oklch.lightness
    wall = ThemeColor(level > 0.72 ? 0xA4A8AC : 0xD3D7DB, level < 0.42 ? 0x71767B : 0x363A3F)
    floor = ThemeColor(0xB7BDC3, 0x4D5359)
  }
}

public struct StageBackdrop: View {
  private let colors: StageColors
  private let floor: CGFloat
  private let spread: CGFloat

  /// - Parameter spread: How far the light reaches, as a share of half the width. Below 1 it fades out before the edges.
  public init(_ colors: StageColors, floor: CGFloat, spread: CGFloat = 1.7) {
    self.colors = colors
    self.floor = floor
    self.spread = spread
  }

  public var body: some View {
    Canvas { context, size in
      let center = size.width / 2
      let ground = size.height - floor
      func glow(_ color: Color, y: CGFloat, width: CGFloat, height: CGFloat) {
        var layer = context
        layer.translateBy(x: center, y: y)
        layer.scaleBy(x: width, y: height)
        layer.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)), with:
          .radialGradient(Gradient(colors: [color, color.opacity(0.88), color.opacity(0.52), color.opacity(0.16), color.opacity(0)]),
            center: .zero, startRadius: 0, endRadius: 1))
      }
      glow(colors.wall.color, y: ground * 0.65, width: center * spread, height: ground * 0.64)
      glow(colors.floor.color.opacity(0.72), y: ground * 0.97, width: center * spread, height: floor * 0.96)
      glow(.white.opacity(0.16), y: ground * 0.91, width: center * spread * 0.78, height: floor * 0.32)
    }
    .accessibilityHidden(true)
  }
}

public struct VehicleStand: View {
  private let art: VehicleArt

  public init(_ art: VehicleArt) { self.art = art }

  public var body: some View {
    art.background {
      Canvas { context, size in
        let scale = size.width / VehicleBlueprint.canvas.width
        context.scaleBy(x: scale, y: scale)
        let shadow = art.blueprint.shadow
        let ground = VehicleBlueprint.ground
        func shadowSpot(_ x: CGFloat, _ width: CGFloat, _ height: CGFloat, _ opacity: Double) {
          var spot = context
          spot.translateBy(x: x, y: ground)
          spot.scaleBy(x: width, y: height)
          spot.fill(.circle(0, 0, 1), with: .radialGradient(
            Gradient(colors: [.black.opacity(opacity), .black.opacity(opacity * 0.8), .black.opacity(opacity * 0.35), .clear]),
            center: .zero, startRadius: 0, endRadius: 1))
        }
        shadowSpot((shadow.lowerBound + shadow.upperBound) / 2, (shadow.upperBound - shadow.lowerBound) * 0.6, 11, 0.82)
        for wheel in art.blueprint.wheels { shadowSpot(wheel.center.x, wheel.radius * 1.6, 4, 1) }
      }
    }
  }
}
