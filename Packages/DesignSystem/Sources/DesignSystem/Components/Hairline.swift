import SwiftUI

/// The thin line between two things that belong to the same group.
public struct Hairline: View {
  private let axis: Axis

  /// - Parameter axis: The direction the line runs in.
  public init(_ axis: Axis = .horizontal) { self.axis = axis }

  public var body: some View {
    Palette.hairline
      .frame(width: axis == .vertical ? 1 : nil, height: axis == .horizontal ? 1 : nil)
      .accessibilityHidden(true)
  }
}
