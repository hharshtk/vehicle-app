import SwiftUI

/// The one main action on a screen.
public struct PrimaryButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.headline)
      .multilineTextAlignment(.center)
      .frame(maxWidth: .infinity, minHeight: minimumTouchTarget - Spacing.m)
      .padding(.vertical, Spacing.s)
      .padding(.horizontal, Spacing.m)
      .foregroundStyle(isEnabled ? Palette.canvas.color : Palette.secondaryText.color)
      // Not see-through, because forms scroll behind it.
      .background(isEnabled ? Palette.textPrimary.color : Palette.raised.color, in: .capsule)
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
      .opacity(configuration.isPressed ? 0.85 : 1)
      .animation(Motion.tap.animation(reduceMotion: reduceMotion), value: configuration.isPressed)
      .contentShape(.capsule)
  }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
  public static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

/// A quieter button next to the main one.
public struct SecondaryButtonStyle: ButtonStyle {
  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.headline)
      .foregroundStyle(Palette.textPrimary.color)
      .padding(.horizontal, Spacing.l)
      .frame(minHeight: minimumTouchTarget + Spacing.xs)
      .background(Palette.raised.color, in: .capsule)
      .opacity(configuration.isPressed ? 0.7 : 1)
      .contentShape(.capsule)
  }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
  public static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

/// A choice in a row of choices. The chosen one gets an outline and heavier text, so it is never mistaken for the main button.
public struct ChipStyle: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  private let isSelected: Bool
  private let resting: ThemeColor

  public init(isSelected: Bool, resting: ThemeColor = Palette.card) {
    self.isSelected = isSelected
    self.resting = resting
  }

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .labelIconToTitleSpacing(Spacing.xs)
      .font(.subheadline.weight(isSelected ? .semibold : .regular))
      .padding(.horizontal, Spacing.m)
      .frame(minHeight: minimumTouchTarget)
      .foregroundStyle(isSelected ? Palette.textPrimary.color : Palette.textSecondary.color)
      .background(isSelected ? Palette.raised.color : resting.color, in: .capsule)
      .overlay { Capsule().strokeBorder(Palette.textPrimary.color, lineWidth: 1.5).opacity(isSelected ? 1 : 0) }
      .opacity(configuration.isPressed ? 0.7 : 1)
      .animation(Motion.tap.animation(reduceMotion: reduceMotion), value: isSelected)
      .contentShape(.capsule)
      .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

extension ButtonStyle where Self == ChipStyle {
  /// - Parameter resting: Colour while it is not chosen. On a card, use the page's colour.
  public static func chip(isSelected: Bool, on resting: ThemeColor = Palette.card) -> ChipStyle {
    ChipStyle(isSelected: isSelected, resting: resting)
  }
}

/// Words or an icon that stand on their own, such as See all.
///
/// A frame around a button only adds space: SwiftUI reacts to touches on the label alone. So the label gets the size.
public struct QuietButtonStyle: ButtonStyle {
  private let color: ThemeColor?

  public init(_ color: ThemeColor? = nil) { self.color = color }

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle((color ?? Palette.textPrimary).color)
      .frame(minWidth: minimumTouchTarget, minHeight: minimumTouchTarget)
      .opacity(configuration.isPressed ? 0.5 : 1)
      .contentShape(.rect)
  }
}

extension ButtonStyle where Self == QuietButtonStyle {
  public static var quiet: QuietButtonStyle { QuietButtonStyle() }
  public static func quiet(_ color: ThemeColor) -> QuietButtonStyle { QuietButtonStyle(color) }
}

/// The one action of a row, such as Paid or Done.
public struct RowActionStyle: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.subheadline.weight(.semibold))
      .foregroundStyle(Palette.textPrimary.color)
      .padding(.horizontal, Spacing.m)
      .frame(minWidth: 68, minHeight: 36)
      .background(Palette.raised.color, in: .capsule)
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
      .opacity(configuration.isPressed ? 0.7 : 1)
      .animation(Motion.tap.animation(reduceMotion: reduceMotion), value: configuration.isPressed)
      // Looks compact in a row and is still easy to hit.
      .frame(minHeight: minimumTouchTarget)
      .contentShape(.rect)
  }
}

extension ButtonStyle where Self == RowActionStyle {
  public static var rowAction: RowActionStyle { RowActionStyle() }
}
