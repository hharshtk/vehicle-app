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
