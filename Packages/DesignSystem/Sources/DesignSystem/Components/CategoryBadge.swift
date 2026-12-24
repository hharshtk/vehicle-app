import SwiftUI

/// The round icon in front of an entry. Its row must also name the category.
public struct CategoryBadge: View {
  @ScaledMetric(relativeTo: .body) private var size = 38.0
  private let style: CategoryStyle

  public init(_ style: CategoryStyle) { self.style = style }

  public var body: some View {
    Image(systemName: style.symbol)
      .font(.callout.weight(.semibold))
      .foregroundStyle(style.color.color)
      .frame(width: size, height: size)
      .background(style.color.color.opacity(0.13), in: .circle)
      .accessibilityHidden(true)
  }
}
