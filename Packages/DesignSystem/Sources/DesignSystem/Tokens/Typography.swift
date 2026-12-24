import SwiftUI

/// Expanded, semibold numbers with fixed-width digits. All of them scale with Dynamic Type.
///
/// Everything that is not a large number uses the system text styles as they are.
extension Font {
  /// The one big number on a screen.
  public static var heroNumber: Font { number(.largeTitle) }
  /// One digit on the odometer.
  static var odometer: Font { number(.title) }
  /// The main number on a card.
  public static var cardNumber: Font { number(.title2) }

  private static func number(_ style: Font.TextStyle) -> Font {
    .system(style).weight(.semibold).width(.expanded).monospacedDigit()
  }
}
