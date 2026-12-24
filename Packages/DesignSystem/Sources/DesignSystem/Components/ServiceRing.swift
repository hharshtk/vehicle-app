import SwiftUI

/// The life left in a service, as a ring around its symbol. Full just after the service, empty when it is due.
public struct ServiceRing: View, Animatable {
  @ScaledMetric(relativeTo: .body) private var size = 44.0
  private let symbol: String
  private var left: Double
  private let isOverdue: Bool

  /// - Parameter left: From 0, due now, to 1, just done.
  public init(symbol: String, left: Double, isOverdue: Bool = false) {
    self.symbol = symbol
    self.left = min(max(left, 0), 1)
    self.isOverdue = isOverdue
  }

  nonisolated public var animatableData: Double {
    get { left }
    set { left = newValue }
  }

  public var body: some View {
    let color = isOverdue ? Palette.overdue.color : Palette.service.color
    ZStack {
      Circle().stroke(color.opacity(0.16), lineWidth: 4)
      Circle()
        .trim(from: 0, to: left)
        .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
        .rotationEffect(.degrees(-90))
      Image(systemName: symbol).font(.callout.weight(.semibold)).foregroundStyle(color)
    }
    .padding(2)
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}
