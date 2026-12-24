import SwiftUI

/// The colours of one vehicle drawing. Everything painted follows the owner's colour.
struct VehicleInk {
  enum Role {
    case paint, shade, deepShade, light, seam
    case glass, glassLight, trim, arch, metal, darkMetal, seat
  }

  private let paint: RGB
  /// Black parts would melt into a dark wall, so they are drawn in a lighter grey there.
  private let onDark: Bool

  init(paint: RGB, onDark: Bool = false) {
    self.paint = paint
    self.onDark = onDark
  }

  func color(_ role: Role) -> Color {
    switch role {
    case .paint: Color(paint)
    case .shade: Color(paint.mixed(with: Self.shadow, 0.20))
    case .deepShade: Color(paint.mixed(with: Self.shadow, 0.36))
    case .light: Color(paint.mixed(with: Self.sun, paint.oklch.lightness < 0.45 ? 0.28 : 0.50))
    case .seam: Color(paint.mixed(with: Self.shadow, 0.55))
    case .glass: Color(RGB(0x202A35))
    case .glassLight: Color(RGB(0x3C4B5C))
    case .trim: Color(RGB(onDark ? 0x47505B : 0x262B32))
    case .arch: Color(RGB(0x111418))
    case .metal: Color(RGB(0xC3C9D0))
    case .darkMetal: Color(RGB(onDark ? 0x77818D : 0x5B636D))
    case .seat: Color(RGB(onDark ? 0x3B434D : 0x1E2227))
    }
  }

  private static let shadow = RGB(0x0B0E13)
  private static let sun = RGB(0xFFFFFF)
}

extension RGB {
  /// Straight mix of two colours: 0 keeps this one, 1 gives the other.
  func mixed(with other: RGB, _ share: Double) -> RGB {
    RGB(
      red: red + (other.red - red) * share, green: green + (other.green - green) * share,
      blue: blue + (other.blue - blue) * share)
  }
}

extension Color {
  public init(_ rgb: RGB) { self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue) }
}
