import SwiftUI

/// The wall and floor a vehicle stands on, tinted by its paint so the vehicle always stands out.
public struct StageColors: Hashable, Sendable {
  public let wall: ThemeColor
  public let floor: ThemeColor

  public init(paint: RGB) {
    let color = paint.oklch
    // Grey paint has no hue of its own, so it borrows the cool tint of the app's background.
    let hue = color.chroma < Accent.minimumChroma ? Palette.background.light.oklch.hue : color.hue
    let strength = max(color.chroma, 0.05)
    // Pale paint gets a deeper wall in light mode, and dark paint a lighter one in dark mode.
    let light = color.lightness > 0.72 ? max(0.70, color.lightness - 0.15) : 0.885
    let dark = color.lightness < 0.42 ? 0.42 : 0.315

    func tone(_ lightness: Double, _ share: Double) -> RGB {
      RGB(.init(lightness: lightness, chroma: min(strength * share, 0.045), hue: hue))
    }
    wall = ThemeColor(light: tone(light, 0.24), dark: tone(dark, 0.22))
    floor = ThemeColor(light: tone(light - 0.07, 0.26), dark: tone(dark - 0.07, 0.22))
  }
}

/// The wall, garage door and floor behind a vehicle. Two sets of colours blend while one vehicle makes way for the next.
public struct StageBackdrop: View {
  private let from: StageColors
  private let to: StageColors
  private let share: Double
  private let floor: CGFloat

  /// - Parameters:
  ///   - share: 0 shows the first colours, 1 the second.
  ///   - floor: Height of the floor.
  public init(_ from: StageColors, to: StageColors? = nil, share: Double = 0, floor: CGFloat) {
    self.from = from
    self.to = to ?? from
    self.share = share
    self.floor = floor
  }

  public var body: some View {
    let wall = from.wall.color.mix(with: to.wall.color, by: share)
    let door = wall.mix(with: Palette.card.color, by: 0.34)
    VStack(spacing: 0) {
      wall.overlay {
        GeometryReader { geometry in
          let width = min(geometry.size.width * 0.88, 520)
          let height = geometry.size.height * 0.86
          let panels = max(3, Int(height / 62))
          UnevenRoundedRectangle(topLeadingRadius: Radius.control, topTrailingRadius: Radius.control)
            .fill(door)
            .overlay {
              ForEach(1..<panels, id: \.self) { seam in
                wall.frame(height: 2).position(x: width / 2, y: height * Double(seam) / Double(panels))
              }
            }
            .frame(width: width, height: height)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
      }
      from.floor.color.mix(with: to.floor.color, by: share).frame(height: floor)
    }
    .accessibilityHidden(true)
  }
}

/// A vehicle with its shadow, as wide as the space it gets.
public struct VehicleStand: View {
  private let art: VehicleArt

  public init(_ art: VehicleArt) { self.art = art }

  public var body: some View {
    art.background {
      Canvas { context, size in
        let scale = size.width / VehicleBlueprint.canvas.width
        context.scaleBy(x: scale, y: scale)
        let shadow = art.blueprint.shadow
        context.fill(
          Path(ellipseIn: CGRect(x: shadow.lowerBound, y: VehicleBlueprint.ground - 5, width: shadow.upperBound - shadow.lowerBound, height: 11)),
          with: .color(.black.opacity(0.26)))
      }
    }
  }
}
