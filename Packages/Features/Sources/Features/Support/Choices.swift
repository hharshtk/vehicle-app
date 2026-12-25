import DesignSystem
import SwiftUI
import VehicleCore

/// Choices as tiles with a symbol and a name, so each one is easy to find and to hit.
struct ChoiceGrid<Content: View>: View {
  @ScaledMetric(relativeTo: .footnote) private var width = 77.0
  /// Four columns leave room for "Accessories" on one line, even on the narrowest iPhone.
  var columns = 4
  @ViewBuilder let content: Content

  var body: some View {
    TileLayout(minimumWidth: width, maximumColumns: columns, spacing: Spacing.xs) { content }
  }
}

/// As many equal columns as fit. The tiles in a row share the height of the tallest one, which a lazy grid cannot do.
private struct TileLayout: Layout {
  let minimumWidth: CGFloat
  let maximumColumns: Int
  let spacing: CGFloat

  private struct Rows {
    let width: CGFloat
    let columns: Int
    let heights: [CGFloat]
  }

  private func rows(_ width: CGFloat, _ subviews: Subviews) -> Rows {
    let columns = min(maximumColumns, max(1, Int((width + spacing) / (minimumWidth + spacing))))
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
  let name: String
  let symbol: String
  let isSelected: Bool
  let choose: () -> Void

  var body: some View {
    Button(action: choose) {
      VStack(spacing: Spacing.xxs) {
        Image(systemName: symbol)
          .font(.title3)
          .foregroundStyle(isSelected ? Palette.textPrimary.color : Palette.textSecondary.color)
          .frame(minHeight: 26)
        Text(name)
          .font(.footnote.weight(isSelected ? .semibold : .regular))
          .lineLimit(1)
          .minimumScaleFactor(0.75)
      }
      .padding(.horizontal, Spacing.xxs)
      .padding(.vertical, Spacing.s)
      .frame(maxWidth: .infinity, minHeight: 72, maxHeight: .infinity)
      .tile(isSelected: isSelected)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

extension View {
  /// The surface of one choice. The outline marks the chosen one, not only its colour.
  func tile(isSelected: Bool) -> some View { modifier(TileSurface(isSelected: isSelected)) }
}

private struct TileSurface: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let isSelected: Bool

  func body(content: Content) -> some View {
    content
      .background(isSelected ? Palette.raised.color : Palette.surface.color, in: .rect(cornerRadius: Radius.control))
      .overlay {
        RoundedRectangle(cornerRadius: Radius.control).strokeBorder(Palette.textPrimary.color, lineWidth: 1.5).opacity(isSelected ? 1 : 0)
      }
      .contentShape(.rect)
      .animation(Motion.tap.animation(reduceMotion: reduceMotion), value: isSelected)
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

/// The day and the time of an entry.
struct MomentRow: View {
  @Binding var date: Date
  let latest: Date

  var body: some View {
    // The system's date button never gets narrower than its text, so beyond this it would be wider than a small phone.
    DatePicker("Date", selection: $date, in: ...latest).dynamicTypeSize(...DynamicTypeSize.accessibility2)
  }
}

/// A name with a value that opens a menu. The whole row reacts, not only the value.
struct MenuRow<Value: Hashable, Options: View>: View {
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
        .foregroundStyle(Palette.textSecondary.color)
      }
      .frame(minHeight: minimumTouchTarget)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }
}

/// A day that may be left out.
struct OptionalDayRow: View {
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
        LabeledContent(title) { Text("Add date").foregroundStyle(Palette.textSecondary.color) }
          .frame(minHeight: minimumTouchTarget)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
    }
  }
}

/// An amount of money on one line of a form.
struct MoneyRow: View {
  @Environment(GarageModel.self) private var model
  let title: String
  @Binding var text: String
  let currency: Currency

  var body: some View { NumberRow(title: title, text: $text, unit: model.format.symbol(currency)) }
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

/// Chooses the vehicle on stage, on pages about a single vehicle.
struct StageVehicleMenu: ToolbarContent {
  @Environment(GarageModel.self) private var model

  var body: some ToolbarContent {
    ToolbarItem(placement: .topBarTrailing) {
      Menu {
        Picker("Vehicle", selection: Binding { model.current?.id } set: { model.preferences.vehicleOnStage = $0 }) {
          ForEach(model.vehicles) { Text($0.vehicle.name).tag(Optional($0.id)) }
        }
      } label: {
        HStack(spacing: Spacing.xxs) {
          Text(model.current?.vehicle.name ?? "").lineLimit(1)
          Image(systemName: "chevron.up.chevron.down").imageScale(.small)
        }
      }
    }
  }
}
