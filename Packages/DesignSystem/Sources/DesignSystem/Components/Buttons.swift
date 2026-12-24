import SwiftUI

/// The one main action on a screen.
public struct PrimaryButtonStyle: ButtonStyle {
  @Environment(\.accent) private var accent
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
      // The accent reads on a card, so the card's colour reads on the accent.
      .foregroundStyle(isEnabled ? Palette.card.color : Palette.secondaryText.color)
      // Not see-through, because forms scroll behind it.
      .background(isEnabled ? accent : Palette.background.color.mix(with: Palette.secondaryText.color, by: 0.2), in: .capsule)
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
      .opacity(configuration.isPressed ? 0.85 : 1)
      .animation(Motion.tap.animation(reduceMotion: reduceMotion), value: configuration.isPressed)
      .contentShape(.capsule)
  }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
  public static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

/// A choice in a row of choices.
public struct ChipStyle: ButtonStyle {
  @Environment(\.accent) private var accent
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
      .foregroundStyle(isSelected ? Palette.card.color : Palette.text.color)
      .background(isSelected ? accent : resting.color, in: .capsule)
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
  @Environment(\.accent) private var accent
  private let color: ThemeColor?

  public init(_ color: ThemeColor? = nil) { self.color = color }

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(color?.color ?? accent)
      .frame(minWidth: minimumTouchTarget, minHeight: minimumTouchTarget)
      .opacity(configuration.isPressed ? 0.5 : 1)
      .contentShape(.rect)
  }
}

extension ButtonStyle where Self == QuietButtonStyle {
  /// In the vehicle's colour.
  public static var quiet: QuietButtonStyle { QuietButtonStyle() }
  public static func quiet(_ color: ThemeColor) -> QuietButtonStyle { QuietButtonStyle(color) }
}

/// The one action of a row, such as Paid or Done.
public struct RowActionStyle: ButtonStyle {
  @Environment(\.accent) private var accent
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.subheadline.weight(.semibold))
      .foregroundStyle(accent)
      .padding(.horizontal, Spacing.m)
      .frame(minWidth: 68, minHeight: 36)
      // A tinted fill would lower the contrast of the text, so the shape is an outline.
      .overlay { Capsule().strokeBorder(accent.opacity(0.4), lineWidth: 1.5) }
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
