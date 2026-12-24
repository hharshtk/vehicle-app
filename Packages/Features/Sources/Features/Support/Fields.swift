import DesignSystem
import SwiftUI
import VehicleCore

/// The one number a form is about, typed at hero size with its unit right next to it.
struct HeroField: View {
  let title: String
  @Binding var text: String
  var unit = ""
  /// A currency symbol goes where this region writes it.
  var unitLeads = false
  var prompt = "0"

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(title).font(.subheadline).foregroundStyle(Palette.textSecondary.color).accessibilityHidden(true)
      HStack(alignment: .firstTextBaseline, spacing: Spacing.xxs) {
        if unitLeads { unitLabel }
        // The hidden copy gives the field the width of its digits, so the unit stays beside them.
        Text(text.isEmpty ? prompt : text)
          .heroFigure()
          .lineLimit(1)
          .minimumScaleFactor(0.5)
          .padding(.trailing, 2)
          .hidden()
          .overlay(alignment: .leading) {
            TextField(title, text: $text, prompt: Text(prompt).foregroundStyle(Palette.textSecondary.color.opacity(0.45)))
              .keyboardType(.decimalPad)
              .heroFigure()
              .minimumScaleFactor(0.5)
              .frame(minWidth: minimumTouchTarget)
              .accessibilityLabel(title)
          }
        if !unitLeads { unitLabel }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .contentShape(.rect)
  }

  private var unitLabel: some View {
    Text(unit).font(.title3).foregroundStyle(Palette.textSecondary.color).accessibilityHidden(true)
  }
}

/// One line of a form: what it is, then the number and its unit at the end.
struct NumberRow: View {
  @Environment(\.dynamicTypeSize) private var size
  let title: String
  @Binding var text: String
  var unit = ""
  var prompt = "0"
  var isCalculated = false

  var body: some View {
    let isLarge = size.isAccessibilitySize
    let layout =
      isLarge
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.s))
    layout {
      ViewThatFits(in: .horizontal) {
        label(isShort: false)
        label(isShort: true)
      }
      // The field takes any width it is given, so the name goes first.
      .layoutPriority(1)
      .accessibilityHidden(true)
      HStack(alignment: .firstTextBaseline, spacing: Spacing.xxs) {
        TextField(title, text: $text, prompt: Text(prompt).foregroundStyle(Palette.textSecondary.color.opacity(0.5)))
          .keyboardType(.decimalPad)
          .font(.cardNumber)
          .multilineTextAlignment(isLarge ? .leading : .trailing)
          .foregroundStyle(isCalculated ? Palette.textSecondary.color : Palette.textPrimary.color)
          .minimumScaleFactor(0.5)
          .frame(minWidth: 72)
          .accessibilityLabel(isCalculated ? Text("\(title), calculated") : Text(title))
        if !unit.isEmpty {
          Text(unit).font(.subheadline).foregroundStyle(Palette.textSecondary.color).accessibilityHidden(true)
        }
      }
    }
    .frame(maxWidth: .infinity, minHeight: minimumTouchTarget)
    .contentShape(.rect)
  }

  private func label(isShort: Bool) -> some View {
    HStack(spacing: Spacing.xxs) {
      Text(title).foregroundStyle(Palette.textPrimary.color).lineLimit(isShort ? 2 : 1)
      if isCalculated {
        Image(systemName: "equal.circle.fill").imageScale(.small)
        if !isShort { Text("Calculated").font(.footnote) }
      }
    }
    .foregroundStyle(Palette.textSecondary.color)
  }
}

/// An amount of money at hero size.
struct HeroMoneyField: View {
  @Environment(GarageModel.self) private var model
  let title: String
  @Binding var text: String
  let currency: Currency

  var body: some View {
    HeroField(title: title, text: $text, unit: model.format.symbol(currency), unitLeads: model.format.symbolLeads(currency))
  }
}

/// A switch in the colour of data, because the text colour would hide its knob in the dark.
struct SwitchStyle: ToggleStyle {
  func makeBody(configuration: Configuration) -> some View {
    Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch).tint(Palette.data.color)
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
      bar
        // Like the system's own bars, it stops growing before it covers the fields.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, Spacing.margin)
        .padding(.vertical, Spacing.s)
        .frame(maxWidth: 640)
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

  /// A row that sits straight on the page, with a hairline to the next one.
  func plainRow() -> some View {
    frame(maxWidth: .infinity, alignment: .leading)
      .listRowBackground(Color.clear)
      .listRowInsets(EdgeInsets(top: Spacing.xs, leading: Spacing.margin, bottom: Spacing.xs, trailing: Spacing.margin))
      .listRowSeparatorTint(Palette.hairline)
      .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
      .alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] }
  }

  /// The app's colours behind a system form or list.
  func garageForm() -> some View {
    scrollContentBackground(.hidden).background(Palette.background.color).toggleStyle(SwitchStyle())
  }
}

/// Lays children side by side, or below each other when text is very large.
struct AdaptiveRow<Content: View>: View {
  @Environment(\.dynamicTypeSize) private var size
  var spacing = Spacing.m
  var alignment = VerticalAlignment.top
  @ViewBuilder let content: Content

  var body: some View {
    let layout =
      size.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing)) : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
    layout { content }
  }
}
