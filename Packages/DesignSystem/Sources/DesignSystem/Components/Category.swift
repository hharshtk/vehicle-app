import SwiftUI
import VehicleCore

/// Colour, symbol and name for a kind of entry. Always show at least two of them together.
public struct CategoryStyle: Hashable, Sendable {
  public let color: ThemeColor
  public let symbol: String
  public let name: LocalizedStringResource

  public static func == (a: Self, b: Self) -> Bool { a.symbol == b.symbol && a.color == b.color }
  public func hash(into hasher: inout Hasher) { hasher.combine(symbol) }

  private init(_ color: ThemeColor, _ symbol: String, _ name: LocalizedStringResource) {
    self.color = color
    self.symbol = symbol
    self.name = name
  }

  public static let fuel = CategoryStyle(
    Palette.energy, "fuelpump.fill", LocalizedStringResource("category.fuel", defaultValue: "Fuel", bundle: .atURL(Bundle.module.bundleURL)))
  public static let charge = CategoryStyle(
    Palette.energy, "bolt.car.fill", LocalizedStringResource("category.charge", defaultValue: "Charge", bundle: .atURL(Bundle.module.bundleURL)))

  public static let odometer = CategoryStyle(
    Palette.secondaryText, "gauge.with.dots.needle.33percent",
    LocalizedStringResource("category.odometer", defaultValue: "Odometer", bundle: .atURL(Bundle.module.bundleURL)))

  /// Never counts as spending, so it is no expense category.
  public static let loan = CategoryStyle(
    Palette.documents, "banknote.fill", LocalizedStringResource("category.loan", defaultValue: "Loan", bundle: .atURL(Bundle.module.bundleURL)))

  /// A category the owner made. Its name is shown as typed.
  public static func custom(_ name: String, symbol: String) -> CategoryStyle {
    CategoryStyle(Palette.secondaryText, symbol, LocalizedStringResource(stringLiteral: name))
  }

  public static func energy(_ source: EnergySource) -> CategoryStyle { source == .electric ? charge : fuel }

  /// The brief gives colours for five groups. Tax joins documents, and costs on the road stay neutral.
  public static func expense(_ category: ExpenseCategory) -> CategoryStyle {
    func name(_ key: StaticString, _ text: String.LocalizationValue) -> LocalizedStringResource {
      LocalizedStringResource(key, defaultValue: text, bundle: .atURL(Bundle.module.bundleURL))
    }
    return switch category {
    case .service:
      CategoryStyle(Palette.service, "wrench.and.screwdriver.fill", name("category.service", "Service"))
    case .repair: CategoryStyle(Palette.service, "hammer.fill", name("category.repair", "Repair"))
    case .accessories: CategoryStyle(Palette.accessories, "bag.fill", name("category.accessories", "Accessories"))
    case .insurance: CategoryStyle(Palette.documents, "shield.lefthalf.filled", name("category.insurance", "Insurance"))
    case .tax: CategoryStyle(Palette.documents, "building.columns.fill", name("category.tax", "Tax"))
    case .tolls: CategoryStyle(Palette.secondaryText, "road.lanes", name("category.tolls", "Tolls"))
    case .parking: CategoryStyle(Palette.secondaryText, "parkingsign.circle.fill", name("category.parking", "Parking"))
    case .fines: CategoryStyle(Palette.secondaryText, "exclamationmark.bubble.fill", name("category.fines", "Fines"))
    case .cleaning: CategoryStyle(Palette.cleaning, "bubbles.and.sparkles.fill", name("category.cleaning", "Cleaning"))
    case .custom: CategoryStyle(Palette.secondaryText, "tag.fill", name("category.other", "Other"))
    }
  }

  public static let all: [CategoryStyle] =
    [fuel, charge, odometer, loan]
    + [ExpenseCategory.service, .repair, .accessories, .insurance, .tax, .tolls, .parking, .fines, .cleaning, .custom(UUID())]
    .map(expense)
}

public struct CategoryLabel: View {
  private let style: CategoryStyle
  /// Symbols differ in width. One shared column keeps the names of a list in line.
  @ScaledMetric private var iconWidth = 28.0

  public init(_ style: CategoryStyle) { self.style = style }

  public var body: some View {
    Label {
      Text(style.name).foregroundStyle(Palette.text.color)
    } icon: {
      Image(systemName: style.symbol).foregroundStyle(style.color.color)
    }
    .labelReservedIconWidth(iconWidth)
  }
}
