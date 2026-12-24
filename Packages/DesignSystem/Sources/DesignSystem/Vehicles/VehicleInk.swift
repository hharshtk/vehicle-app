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
    case .trim: Color(RGB(onDark ? 0x16191D : 0x0F1216))
    case .arch: Color(RGB(0x111418))
    case .metal: Color(RGB(0xC3C9D0))
    case .darkMetal: Color(RGB(onDark ? 0x77818D : 0x5B636D))
    case .seat: Color(RGB(onDark ? 0x3B434D : 0x1E2227))
    }
  }

  // Reflections are anchored to each panel, so the same finish works on a van or a small fuel tank.
  func fill(_ path: Path, role: Role, in context: GraphicsContext) {
    let box = path.boundingRect
    func tone(_ amount: Double) -> Color {
      Color(paint.mixed(with: amount < 0 ? Self.shadow : Self.sun, abs(amount)))
    }
    func wash(_ stops: [(CGFloat, Color)], horizontal: Bool = false) {
      context.fill(path, with: .linearGradient(
        Gradient(stops: stops.map { .init(color: $0.1, location: $0.0) }),
        startPoint: box.origin, endPoint: horizontal ? CGPoint(x: box.maxX, y: box.minY) : CGPoint(x: box.minX, y: box.maxY)))
    }
    switch role {
    case .paint:
      wash([(0, tone(0.58)), (0.035, tone(0.16)), (0.15, tone(-0.08)), (0.36, tone(-0.25)),
        (0.45, tone(0.12)), (0.49, tone(0.23)), (0.52, tone(0.02)), (0.56, tone(-0.21)),
        (0.67, tone(-0.04)), (0.84, tone(-0.25)), (0.95, tone(-0.6)), (1, tone(-0.86))])
      wash([(0, .black.opacity(0.48)), (0.10, .clear), (0.23, .white.opacity(0.08)),
        (0.32, .black.opacity(0.14)), (0.68, .clear), (0.82, .white.opacity(0.12)),
        (0.95, .clear), (1, .black.opacity(0.45))], horizontal: true)
    case .shade:
      wash([(0, tone(-0.31)), (0.38, tone(-0.63)), (0.47, tone(-0.36)), (0.53, tone(-0.08)),
        (0.6, tone(-0.42)), (1, tone(-0.79))])
    case .glass:
      wash([(0, Color(RGB(0x788491))), (0.12, Color(RGB(0x47525F))), (0.5, Color(RGB(0x202733))),
        (0.84, Color(RGB(0x11171C))), (1, Color(RGB(0x283039)))])
      wash([(0, .black.opacity(0.5)), (0.12, .clear), (0.52, .black.opacity(0.35)),
        (0.78, .clear), (1, .white.opacity(0.13))], horizontal: true)
    case .glassLight:
      wash([(0, .white.opacity(0.23)), (1, .clear)])
    case .trim, .metal, .darkMetal:
      let base = color(role)
      wash([(0, base.mix(with: .white, by: 0.20)), (0.18, base), (0.56, base.mix(with: .black, by: 0.45)), (1, base)])
    default: context.fill(path, with: .color(color(role)))
    }
  }

  static let dust = Color(RGB(0xB59B72))
  static let grime = Color(RGB(0x8C7550))
  static let tail = Color(RGB(0xCC1522))
  static let lens = Color(RGB(0xD7E9FD))
  static let tyre = Color(RGB(0x101114))
  static let tread = Color(RGB(0x2B2E34))
  static let rim = Color(RGB(0xD1D8DF))
  static let rimShade = Color(RGB(0x818A96))
  static let gap = Color(RGB(0x17191B))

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
