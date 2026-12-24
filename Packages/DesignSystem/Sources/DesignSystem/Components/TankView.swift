import SwiftUI

/// A fuel tank, gas cylinder or battery that fills as the amount is typed.
public struct TankView: View {
  public enum Kind: Sendable { case tank, cylinder, battery }

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  private let kind: Kind
  private let level: Double

  /// - Parameter level: From 0, empty, to 1, full.
  public init(_ kind: Kind, level: Double) {
    self.kind = kind
    self.level = min(max(level, 0), 1)
  }

  public var body: some View {
    let body = TankShape(kind: kind)
    ZStack {
      body.fill(Palette.secondaryText.color.opacity(0.14))
      Liquid(level: level, color: Palette.liquid.color).clipShape(body)
      body.stroke(Palette.secondaryText.color.opacity(0.55), lineWidth: 2)
      GeometryReader { geometry in
        Image(systemName: symbol)
          .font(.title3)
          .foregroundStyle(level > 0.38 ? Color(Palette.text.light) : Palette.secondaryText.color)
          .position(x: geometry.size.width / 2, y: geometry.size.height * 0.76)
      }
    }
    .animation(Motion.count.animation(reduceMotion: reduceMotion), value: level)
    .aspectRatio(0.62, contentMode: .fit)
    .accessibilityHidden(true)
  }

  private var symbol: String {
    switch kind {
    case .tank: "fuelpump.fill"
    case .cylinder: "flame.fill"
    case .battery: "bolt.fill"
    }
  }
}

private struct TankShape: Shape {
  let kind: TankView.Kind

  func path(in rect: CGRect) -> Path {
    let cap = rect.height * 0.07
    let body = CGRect(x: rect.minX, y: rect.minY + cap, width: rect.width, height: rect.height - cap)
    let (capWidth, capX, radius): (CGFloat, CGFloat, CGFloat) =
      switch kind {
      case .tank: (rect.width * 0.30, rect.minX + rect.width * 0.58, rect.width * 0.18)
      case .cylinder: (rect.width * 0.26, rect.midX - rect.width * 0.13, rect.width * 0.42)
      case .battery: (rect.width * 0.40, rect.midX - rect.width * 0.20, rect.width * 0.14)
      }
    let neck = CGRect(x: capX, y: rect.minY, width: capWidth, height: cap * 2)
    return Path(roundedRect: body, cornerRadius: radius)
      .union(Path(roundedRect: neck, cornerRadius: cap * 0.5))
  }
}
