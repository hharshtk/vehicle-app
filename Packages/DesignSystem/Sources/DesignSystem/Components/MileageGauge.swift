import SwiftUI

/// An instrument dial from the worst tank to the best. Further right always means further per tank.
public struct MileageGauge: View, Animatable {
  @Environment(\.accent) private var accent
  /// Where the needle points, from 0 to 1.
  private var needle: Double
  private let average: Double?
  private let isDry: Bool

  /// - Parameters:
  ///   - value: From 0 at the worst end to 1 at the best. `nil` shows a dry gauge.
  ///   - average: Where the usual figure sits on the same scale.
  public init(value: Double?, average: Double? = nil) {
    needle = min(max(value ?? 0, 0), 1)
    self.average = average.map { min(max($0, 0), 1) }
    isDry = value == nil
  }

  nonisolated public var animatableData: Double {
    get { needle }
    set { needle = newValue }
  }

  nonisolated private static let start = 160.0
  nonisolated private static let sweep = 220.0

  public var body: some View {
    Canvas { context, size in
      let width = size.width * 0.095
      let radius = size.width / 2 - width / 2 - 1
      let center = CGPoint(x: size.width / 2, y: radius + width / 2 + 1)

      func point(_ share: Double, _ distance: Double) -> CGPoint {
        let angle = Angle.degrees(Self.start + Self.sweep * share).radians
        return CGPoint(x: center.x + cos(angle) * distance, y: center.y + sin(angle) * distance)
      }
      func arc(from: Double, to: Double) -> Path {
        Path {
          $0.addArc(
            center: center, radius: radius, startAngle: .degrees(Self.start + Self.sweep * from),
            endAngle: .degrees(Self.start + Self.sweep * to), clockwise: false)
        }
      }
      let round = StrokeStyle(lineWidth: width, lineCap: .round)
      context.stroke(arc(from: 0, to: 1), with: .color(Palette.secondaryText.color.opacity(0.2)), style: round)
      if !isDry { context.stroke(arc(from: 0, to: max(needle, 0.001)), with: .color(accent), style: round) }

      for step in 0...8 {
        let share = Double(step) / 8
        let long = step.isMultiple(of: 4)
        var tick = Path()
        tick.move(to: point(share, radius - width * 0.95))
        tick.addLine(to: point(share, radius - width * (long ? 1.9 : 1.45)))
        context.stroke(tick, with: .color(Palette.secondaryText.color.opacity(0.55)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
      }
      if let average {
        var mark = Path()
        mark.move(to: point(average, radius - width * 0.75))
        mark.addLine(to: point(average, radius + width * 0.75))
        context.stroke(mark, with: .color(Palette.card.color), style: StrokeStyle(lineWidth: 6))
        context.stroke(mark, with: .color(Palette.text.color), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
      }
      var hand = Path()
      hand.move(to: point(needle, -radius * 0.14))
      hand.addLine(to: point(needle, radius - width * 2.1))
      let ink = isDry ? Palette.secondaryText.color : Palette.text.color
      context.stroke(hand, with: .color(ink), style: StrokeStyle(lineWidth: size.width * 0.03, lineCap: .round))
      context.fill(.circle(center.x, center.y, size.width * 0.05), with: .color(ink))
      context.fill(.circle(center.x, center.y, size.width * 0.02), with: .color(Palette.card.color))
    }
    .aspectRatio(1.42, contentMode: .fit)
    .environment(\.layoutDirection, .leftToRight)
    .accessibilityHidden(true)
  }
}
