import DesignSystem
import SwiftUI
import VehicleCore

/// Choices as tiles with a symbol and a name, so each one is easy to find and to hit.
struct ChoiceGrid<Content: View>: View {
  @ScaledMetric(relativeTo: .footnote) private var width = 76.0
  @ViewBuilder let content: Content

  var body: some View {
    TileLayout(minimumWidth: width, spacing: Spacing.xs) { content }
  }
}

/// As many equal columns as fit. The tiles in a row share the height of the tallest one, which a lazy grid cannot do.
private struct TileLayout: Layout {
  let minimumWidth: CGFloat
  let spacing: CGFloat

  private struct Rows {
    let width: CGFloat
    let columns: Int
    let heights: [CGFloat]
  }

  private func rows(_ width: CGFloat, _ subviews: Subviews) -> Rows {
    let columns = max(1, Int((width + spacing) / (minimumWidth + spacing)))
    let tile = (width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
    let heights = stride(from: 0, to: subviews.count, by: columns).map { start in
      subviews[start..<min(start + columns, subviews.count)].map { $0.sizeThatFits(.init(width: tile, height: nil)).height }.max() ?? 0
    }
    return Rows(width: tile, columns: columns, heights: heights)
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: minimumWidth * 4 + spacing * 3, height: 0)).width
    let heights = rows(width, subviews).heights
    return CGSize(width: width, height: heights.reduce(0, +) + spacing * CGFloat(max(heights.count - 1, 0)))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let rows = rows(bounds.width, subviews)
    var y = bounds.minY
    for (row, height) in rows.heights.enumerated() {
      for column in 0..<rows.columns where row * rows.columns + column < subviews.count {
        subviews[row * rows.columns + column].place(
          at: CGPoint(x: bounds.minX + CGFloat(column) * (rows.width + spacing), y: y), proposal: .init(width: rows.width, height: height))
      }
      y += height + spacing
    }
  }
}

extension View {
  /// Lets a row of chips scroll to both edges of the card it is in, and no further.
  func scrollsAcrossCard() -> some View {
    scrollIndicators(.hidden).contentMargins(.horizontal, Spacing.m, for: .scrollContent).padding(.horizontal, -Spacing.m)
  }
}

struct ChoiceTile: View {
  @Environment(\.accent) private var accent
  let name: String
  let symbol: String
  var color: Color?
  let isSelected: Bool
  let choose: () -> Void

  var body: some View {
    Button(action: choose) {
      VStack(spacing: Spacing.xxs) {
        Image(systemName: symbol)
          .font(.title3)
          .foregroundStyle(color ?? Palette.secondaryText.color)
          .frame(minHeight: 26)
        Text(name)
          .font(.footnote.weight(isSelected ? .semibold : .regular))
          .lineLimit(2)
          .multilineTextAlignment(.center)
          .minimumScaleFactor(0.8)
      }
      .padding(.horizontal, Spacing.xxs)
      .padding(.vertical, Spacing.s)
      .frame(maxWidth: .infinity, minHeight: 72, maxHeight: .infinity)
      .background(Palette.card.color, in: .rect(cornerRadius: Radius.control))
      .overlay {
        RoundedRectangle(cornerRadius: Radius.control).strokeBorder(accent, lineWidth: 2.5).opacity(isSelected ? 1 : 0)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

/// Picks a day with no time and no time zone.
struct DayPicker: View {
  private let title: LocalizedStringKey
  @Binding private var day: CalendarDate
  private let earliest: CalendarDate?
  private let latest: CalendarDate?

  init(_ title: LocalizedStringKey, day: Binding<CalendarDate>, from earliest: CalendarDate? = nil, through latest: CalendarDate? = nil) {
    self.title = title
    _day = day
    self.earliest = earliest
    self.latest = latest
  }

  var body: some View {
    let first = earliest?.start(in: .gmt) ?? .distantPast
    let last = latest?.start(in: .gmt) ?? .distantFuture
    DatePicker(
      title, selection: Binding { day.start(in: .gmt) } set: { day = CalendarDate($0, in: .gmt) }, in: first...max(first, last),
      displayedComponents: .date
    )
    .environment(\.timeZone, .gmt)
  }
}

/// A name with a value that opens a menu. The whole row reacts, not only the value.
struct MenuRow<Value: Hashable, Options: View>: View {
  @Environment(\.accent) private var accent
  private let title: LocalizedStringKey
  private let value: String
  @Binding private var selection: Value
  private let options: Options

  init(_ title: LocalizedStringKey, value: String, selection: Binding<Value>, @ViewBuilder options: () -> Options) {
    (self.title, self.value) = (title, value)
    _selection = selection
    self.options = options()
  }

  var body: some View {
    Menu {
      Picker(title, selection: $selection) { options }.pickerStyle(.inline).labelsHidden()
    } label: {
      LabeledContent(title) {
        HStack(spacing: Spacing.xxs) {
          Text(value)
          Image(systemName: "chevron.up.chevron.down").imageScale(.small).accessibilityHidden(true)
        }
        .foregroundStyle(accent)
      }
      .frame(minHeight: minimumTouchTarget)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }
}

/// A day that may be left out.
struct OptionalDayRow: View {
  @Environment(\.accent) private var accent
  let title: LocalizedStringKey
  @Binding var day: CalendarDate?
  let suggestion: CalendarDate

  var body: some View {
    if let chosen = day {
      HStack(spacing: Spacing.xs) {
        DayPicker(title, day: Binding { chosen } set: { day = $0 })
        Button("Remove date", systemImage: "xmark.circle.fill") { day = nil }
          .labelStyle(.iconOnly)
          .buttonStyle(.quiet(Palette.secondaryText))
      }
    } else {
      // The whole row, because people tap the name as often as the words next to it.
      Button { day = suggestion } label: {
        LabeledContent(title) { Text("Add date").foregroundStyle(accent) }
          .frame(minHeight: minimumTouchTarget)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
    }
  }
}

/// An amount of money with the currency's symbol.
struct MoneyField: View {
  @Environment(GarageModel.self) private var model
  let title: String
  @Binding var text: String
  let currency: Currency
  var font = Font.heroNumber

  var body: some View { NumberField(title: title, text: $text, unit: model.format.symbol(currency), font: font) }
}

/// Opens the list of currencies.
struct CurrencyRow: View {
  @Binding var currency: Currency
  @State private var isOpen = false

  var body: some View {
    Button { isOpen = true } label: {
      LabeledContent("Currency", value: currency.rawValue).frame(minHeight: minimumTouchTarget)
    }
    .foregroundStyle(Palette.text.color)
    .sheet(isPresented: $isOpen) { NavigationStack { CurrencyList(selection: $currency) } }
  }
}
