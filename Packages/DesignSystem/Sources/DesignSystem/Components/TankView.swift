import SwiftUI

/// A slim level that rises as the amount is typed. The symbol says whether it is fuel, gas or charge.
public struct TankView: View {
  public enum Kind: Sendable { case tank, cylinder, battery }

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @ScaledMetric(relativeTo: .footnote) private var symbolWidth = 18.0
  private let kind: Kind
  private let level: Double

  private static let width: CGFloat = 10

  /// - Parameter level: From 0, empty, to 1, full.
  public init(_ kind: Kind, level: Double) {
    self.kind = kind
    self.level = min(max(level, 0), 1)
  }

  public var body: some View {
    VStack(spacing: Spacing.xs) {
      Capsule()
        .fill(Palette.raised.color)
        .overlay {
          GeometryReader { geometry in
            // Never shorter than it is wide, so the first drop already looks like a level.
            let height = level > 0 ? max(geometry.size.height * level, Self.width) : 0
            Capsule()
              .fill(Palette.data.color)
              .frame(height: height)
              .frame(maxHeight: .infinity, alignment: .bottom)
          }
        }
        .frame(width: Self.width)
      Image(systemName: symbol)
        .font(.footnote)
        .foregroundStyle(level > 0 ? Palette.data.color : Palette.textSecondary.color)
        .frame(width: symbolWidth)
    }
    .animation(Motion.move.animation(reduceMotion: reduceMotion), value: level)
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
