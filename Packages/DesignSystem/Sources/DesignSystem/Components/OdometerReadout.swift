import SwiftUI

/// The odometer as a row of number wheels. A new reading rolls them forward like the real thing.
public struct OdometerReadout: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @ScaledMetric(relativeTo: .title) private var digitHeight = 38.0
  private let value: Int
  private let unit: String

  /// Real odometers have six wheels.
  private static let minimumDigits = 6

  public init(_ value: Int, unit: String) {
    self.value = max(0, value)
    self.unit = unit
  }

  public var body: some View {
    let digits = max(Self.minimumDigits, String(value).count)
    HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
      Group {
        if reduceMotion {
          Wheels(value: Double(value), digits: digits, height: digitHeight).id(value).transition(.opacity)
        } else {
          Wheels(value: Double(value), digits: digits, height: digitHeight)
        }
      }
      Text(unit).font(.headline).foregroundStyle(Palette.secondaryText.color)
    }
    .animation(Motion.count.animation(reduceMotion: reduceMotion), value: value)
    .environment(\.layoutDirection, .leftToRight)
    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
  }
}

private struct Wheels: View, Animatable {
  var value: Double
  let digits: Int
  let height: CGFloat

  nonisolated var animatableData: Double {
    get { value }
    set { value = newValue }
  }

  var body: some View {
    // Zeros in front of the number are quiet.
    let used = max(1, String(Int(value.rounded(.down))).count)
    HStack(spacing: 3) {
      ForEach((0..<digits).reversed(), id: \.self) { place in
        Wheel(position: position(of: place), height: height).opacity(place < used ? 1 : 0.32)
      }
    }
    .alignmentGuide(.firstTextBaseline) { $0[.bottom] - $0.height * 0.26 }
  }

  /// The last wheel turns evenly. Each other one moves only while the wheel to its right goes from 9 to 0.
  private func position(of place: Int) -> Double {
    let turned = value / pow(10, Double(place))
    let whole = turned.rounded(.down)
    guard place > 0 else { return turned.truncatingRemainder(dividingBy: 10) }
    let step = pow(10, Double(place))
    let intoNext = value - whole * step - (step - 1)
    return (whole + max(0, intoNext)).truncatingRemainder(dividingBy: 10)
  }
}

private struct Wheel: View {
  let position: Double
  let height: CGFloat

  var body: some View {
    let digit = Int(position)
    let turn = position - Double(digit)
    ZStack {
      number(digit).offset(y: -turn * height)
      if turn > 0 { number((digit + 1) % 10).offset(y: (1 - turn) * height) }
    }
    .frame(width: height * 0.72, height: height)
    .background(Palette.card.color)
    .clipShape(.rect(cornerRadius: height * 0.2))
  }

  private func number(_ digit: Int) -> some View {
    Text(digit, format: .number).font(.odometer).foregroundStyle(Palette.text.color).fixedSize()
  }
}
