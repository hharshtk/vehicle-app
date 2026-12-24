import SwiftUI

extension EnvironmentValues {
  /// The colour of the vehicle on screen, adjusted so it can be read. Set it with `accent(_:)`.
  @Entry public var accent: Color = Palette.text.color
}

extension View {
  /// Uses a vehicle's colour for controls and for the app's own drawings.
  public func accent(_ accent: ThemeColor) -> some View {
    environment(\.accent, accent.color).tint(accent.color)
  }
}
