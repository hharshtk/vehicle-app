import DesignSystem
import SwiftUI
import VehicleCore

/// A row on the line of the journey: a mark, what belongs to it, and the line that runs on to its neighbours.
struct JourneyStop<Mark: View, Content: View>: View {
  /// The same width in every row, so the pieces of line meet.
  @ScaledMetric(relativeTo: .body) private var scaledWidth = 38.0
  let above: Journey.Line?
  let below: Journey.Line?
  /// Space over the mark.
  var top = Spacing.xs
  var bottom = Spacing.xs
  @ViewBuilder let mark: Mark
  @ViewBuilder let content: Content

  /// Very large text needs the width more than the line does.
  private var width: CGFloat { min(scaledWidth, 52) }

  var body: some View {
    HStack(alignment: .journeyMark, spacing: Spacing.s) {
      mark.frame(width: width)
      content.frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.top, top)
    .padding(.bottom, bottom)
    .backgroundPreferenceValue(MarkCenter.self) { center in
      GeometryReader { geometry in
        let middle = center.map { geometry[$0].y } ?? 0
        JourneyLine(line: above).frame(height: middle)
        JourneyLine(line: below).frame(height: max(0, geometry.size.height - middle)).offset(y: middle)
      }
      .frame(width: width)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityHidden(true)
    }
  }
}

/// Where the line passes through a mark.
private struct MarkCenter: PreferenceKey {
  static let defaultValue: Anchor<CGPoint>? = nil
  static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) { value = value ?? nextValue() }
}

extension VerticalAlignment {
  private enum JourneyMark: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context[VerticalAlignment.center] }
  }
  /// The middle of a mark, level with the middle of the first line of text.
  static let journeyMark = VerticalAlignment(JourneyMark.self)
}

private struct JourneyLine: View {
  let line: Journey.Line?

  var body: some View {
    if let line {
      GeometryReader { geometry in
        Path { path in
          path.move(to: CGPoint(x: geometry.size.width / 2, y: 0))
          path.addLine(to: CGPoint(x: geometry.size.width / 2, y: geometry.size.height))
        }
        .stroke(Palette.distance.color.opacity(0.45), style: line == .broken ? StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 7]) : StrokeStyle(lineWidth: 3))
      }
    }
  }
}

/// The symbol of a row, where the line passes through. Colour, size and symbol all say what kind of row it is.
struct JourneyMark: View {
  enum Kind { case refill, partialRefill, drive, expense, other }

  @ScaledMetric(relativeTo: .body) private var unit = 1.0
  let kind: Kind
  let symbol: String

  var body: some View {
    let size = min(unit, 1.35) * diameter
    Image(systemName: symbol)
      .font(.system(size: size * 0.44, weight: .semibold))
      .foregroundStyle(kind == .refill ? Palette.canvas.color : color)
      .frame(width: size, height: size)
      .background { surface }
      .anchorPreference(key: MarkCenter.self, value: .center) { $0 }
      .accessibilityHidden(true)
  }

  /// Fill-ups are the milestones, so they are the largest.
  private var diameter: CGFloat {
    switch kind {
    case .refill, .partialRefill: 38
    case .drive, .expense, .other: 28
    }
  }

  private var color: Color {
    switch kind {
    case .refill, .partialRefill: Palette.fuel.color
    case .drive: Palette.distance.color
    case .expense: Palette.expense.color
    case .other: Palette.textSecondary.color
    }
  }

  @ViewBuilder private var surface: some View {
    // The canvas below hides the line.
    switch kind {
    case .refill: Circle().fill(color)
    case .partialRefill: Circle().fill(Palette.canvas.color).strokeBorder(color, lineWidth: 2)
    case .drive: Circle().fill(Palette.canvas.color)
    case .expense, .other: Circle().fill(Palette.canvas.color).overlay { Circle().fill(color.opacity(Palette.tint * 2)) }
    }
  }
}

/// Keeps the line going past a row that has no symbol of its own.
struct NoMark: View {
  var body: some View {
    Color.clear.frame(width: 1, height: 1).anchorPreference(key: MarkCenter.self, value: .center) { $0 }.accessibilityHidden(true)
  }
}

/// The odometer moving on, from one refill to the next.
struct OdometerRoute: View {
  let odometer: JourneyText.Odometer
  /// Dashed like the line beside it, when something on the way is missing.
  let isBroken: Bool

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Spacing.xs) {
        Text("Odometer \(odometer.from)").fixedSize()
        track.frame(minWidth: 28, maxWidth: .infinity)
        Text(odometer.to).fixedSize()
      }
      Text("Odometer \(odometer.from) to \(odometer.to)")
    }
    .font(.footnote)
    .foregroundStyle(Palette.textSecondary.color)
  }

  private var track: some View {
    HStack(spacing: 0) {
      Circle().frame(width: 5, height: 5)
      Line().stroke(style: StrokeStyle(lineWidth: 1.5, lineCap: isBroken ? .round : .butt, dash: isBroken ? [1.5, 4.5] : [])).frame(height: 5)
      Image(systemName: "chevron.forward").font(.system(size: 8, weight: .heavy))
    }
    .foregroundStyle(Palette.distance.color.opacity(0.7))
  }

  private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
      Path { path in
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
      }
    }
  }
}

/// A figure and its name. No number of the journey stands without one.
struct JourneyFigure: Identifiable, Equatable {
  let name: String
  let value: String
  var id: String { name }

  /// "Fuel efficiency 17.9 km/L"
  var spoken: String { "\(name) \(value)" }
}

/// Figures in columns of the same width, or in lines below each other when they do not fit.
struct JourneyFigures: View {
  let figures: [JourneyFigure]

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .top, spacing: Spacing.s) {
        ForEach(figures) { figure in
          VStack(alignment: .leading, spacing: 1) {
            name(figure)
            value(figure)
          }
          .fixedSize()
          .frame(maxWidth: .infinity, alignment: .leading)
        }
      }
      VStack(alignment: .leading, spacing: Spacing.xxs) {
        ForEach(figures) { figure in
          ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
              name(figure).fixedSize()
              Spacer(minLength: 0)
              value(figure).fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
              name(figure)
              value(figure)
            }
          }
        }
      }
    }
  }

  private func name(_ figure: JourneyFigure) -> some View {
    Text(figure.name).font(.caption).foregroundStyle(Palette.textSecondary.color)
  }

  private func value(_ figure: JourneyFigure) -> some View {
    Text(figure.value).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.textPrimary.color)
  }
}
