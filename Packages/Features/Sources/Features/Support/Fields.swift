import DesignSystem
import SwiftUI

/// A number with its unit. Large digits, because this is what people type at the pump.
struct NumberField: View {
  let title: String
  @Binding var text: String
  var unit = ""
  var prompt = "0"
  var isCalculated = false
  var font = Font.cardNumber

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.xxs) {
      HStack(spacing: Spacing.xxs) {
        Text(title).lineLimit(2)
        if isCalculated {
          Image(systemName: "equal.circle.fill").imageScale(.small).accessibilityHidden(true)
          Text("Calculated").fontWeight(.semibold)
        }
      }
      .font(.footnote)
      .foregroundStyle(Palette.secondaryText.color)
      .accessibilityHidden(true)

      HStack(alignment: .firstTextBaseline, spacing: Spacing.xxs) {
        TextField(title, text: $text, prompt: Text(prompt).foregroundStyle(Palette.secondaryText.color.opacity(0.5)))
          .keyboardType(.decimalPad)
          .font(font)
          .foregroundStyle(isCalculated ? Palette.secondaryText.color : Palette.text.color)
          .minimumScaleFactor(0.5)
          .accessibilityLabel(isCalculated ? Text("\(title), calculated") : Text(title))
        if !unit.isEmpty {
          Text(unit).font(.subheadline).foregroundStyle(Palette.secondaryText.color).accessibilityHidden(true)
        }
      }
    }
    .contentShape(.rect)
  }
}

/// A round button that closes a sheet.
struct CloseButton: ToolbarContent {
  @Environment(\.dismiss) private var dismiss

  var body: some ToolbarContent {
    ToolbarItem(placement: .cancellationAction) {
      Button("Close", systemImage: "xmark") { dismiss() }
    }
  }
}

/// A button at the bottom that stays above the keyboard.
struct BottomBar<Content: View>: ViewModifier {
  @ViewBuilder let bar: Content

  func body(content: Self.Content) -> some View {
    content.safeAreaBar(edge: .bottom) {
      bar.padding(.horizontal, Spacing.m).padding(.vertical, Spacing.s)
    }
  }
}

/// A system form in the app's colours.
struct GarageForm<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View {
    Form { Group { content }.listRowBackground(Palette.card.color) }.garageForm()
  }
}

extension View {
  func bottomBar(@ViewBuilder _ bar: () -> some View) -> some View { modifier(BottomBar(bar: bar)) }

  /// The app's colours behind a system form or list.
  func garageForm() -> some View {
    scrollContentBackground(.hidden).background(Palette.background.color)
  }
}

/// Lays children side by side, or below each other when text is very large.
struct AdaptiveRow<Content: View>: View {
  @Environment(\.dynamicTypeSize) private var size
  var spacing = Spacing.m
  @ViewBuilder let content: Content

  var body: some View {
    let layout =
      size.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing)) : AnyLayout(HStackLayout(alignment: .top, spacing: spacing))
    layout { content }
  }
}
