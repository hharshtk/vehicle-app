import SwiftUI

extension Font {
  /// The one big number on a screen.
  public static var heroNumber: Font { number(.largeTitle) }
  /// One digit on the odometer.
  static var odometer: Font { number(.title) }
  /// The main number on a card.
  public static var cardNumber: Font { number(.title2) }

  private static func number(_ style: Font.TextStyle) -> Font {
    .system(style).weight(.medium).monospacedDigit()
  }
}

extension View {
  public func heroFigure() -> some View { modifier(HeroFigure()) }
}

private struct HeroFigure: ViewModifier {
  @ScaledMetric(relativeTo: .largeTitle) private var size = 60.0

  func body(content: Content) -> some View {
    content.font(.system(size: size, weight: .medium)).monospacedDigit()
  }
}
