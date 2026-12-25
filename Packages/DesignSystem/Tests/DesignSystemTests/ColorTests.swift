import Testing
@testable import DesignSystem

@Suite("Colour")
struct ColorTests {
  static let textColors: [(String, ThemeColor)] = [
    ("text", Palette.text), ("secondaryText", Palette.secondaryText), ("energy", Palette.energy),
    ("service", Palette.service), ("documents", Palette.documents), ("cleaning", Palette.cleaning),
    ("accessories", Palette.accessories), ("overdue", Palette.overdue),
    ("fuel", Palette.fuel), ("distance", Palette.distance), ("expense", Palette.expense), ("good", Palette.good),
  ]

  func lowestContrast(_ color: ThemeColor) -> Double {
    min(
      color.light.contrast(with: Palette.card.light), color.light.contrast(with: Palette.background.light),
      color.dark.contrast(with: Palette.card.dark), color.dark.contrast(with: Palette.background.dark))
  }

  @Test func contrastMatchesKnownValues() {
    #expect(abs(RGB(0x000000).contrast(with: RGB(0xFFFFFF)) - 21) < 0.001)
    #expect(abs(RGB(0x777777).contrast(with: RGB(0xFFFFFF)) - 4.48) < 0.01)
  }

  @Test(arguments: textColors)
  func everyTextColorIsReadable(name: String, color: ThemeColor) {
    #expect(lowestContrast(color) >= 4.5, "\(name)")
  }

  /// The surface behind a drive in the journey.
  @Test(arguments: [Palette.text, Palette.secondaryText, Palette.distance, Palette.good])
  func textIsReadableOnATintedSurface(color: ThemeColor) {
    func mix(_ top: RGB, _ bottom: RGB) -> RGB {
      func part(_ a: Double, _ b: Double) -> Double { a * Palette.tint + b * (1 - Palette.tint) }
      return RGB(red: part(top.red, bottom.red), green: part(top.green, bottom.green), blue: part(top.blue, bottom.blue))
    }
    #expect(color.light.contrast(with: mix(Palette.distance.light, Palette.background.light)) >= 4.5)
    #expect(color.dark.contrast(with: mix(Palette.distance.dark, Palette.background.dark)) >= 4.5)
  }

  @Test(arguments: Paint.allCases)
  func everyPaintGivesAReadableAccent(paint: Paint) {
    #expect(lowestContrast(paint.accent) >= 4.5)
  }

  @Test(arguments: [Paint.white, .silver, .gray, .black])
  func paintWithoutAHueUsesTheTextColor(paint: Paint) {
    #expect(paint.accent == Palette.text)
  }

  @Test(arguments: [Paint.red, .orange, .yellow, .green, .teal, .blue, .navy, .maroon])
  func theAccentKeepsTheHueOfThePaint(paint: Paint) {
    for accent in [paint.accent.light, paint.accent.dark] {
      #expect(accent.oklch.chroma > 0.03)
      #expect(abs(accent.oklch.hue - paint.rgb.oklch.hue) < 0.05)
    }
  }

  /// Any colour an owner could pick, on a coarse grid.
  @Test func noPaintAtAllGivesAnUnreadableAccent() {
    let steps = stride(from: UInt32(0), through: 255, by: 51)
    for r in steps {
      for g in steps {
        for b in steps {
          let paint = RGB(r << 16 | g << 8 | b)
          #expect(lowestContrast(Accent.color(forPaint: paint)) >= 4.5, "\(paint.hex)")
        }
      }
    }
  }

  @Test func readsAndWritesHex() {
    #expect(RGB(hex: "#1F4E8C")?.hex == "#1F4E8C")
    #expect(RGB(hex: "1F4E8C")?.hex == "#1F4E8C")
    #expect(RGB(hex: "#12") == nil)
    #expect(RGB(hex: "#GGGGGG") == nil)
  }
}

@Suite("Tokens")
struct TokenTests {
  @Test func motionMatchesTheBrief() {
    #expect(Motion.allCases.map(\.duration) == [0.20, 0.35, 0.50, 0.60, 0.55])
  }

  @Test func layoutMatchesTheBrief() {
    #expect(Spacing.all == [4, 8, 12, 16, 24, 32])
    #expect(Radius.card == 20)
    #expect(Radius.control == 12)
  }

  @Test func everyCategoryHasItsOwnSymbol() {
    #expect(Set(CategoryStyle.all.map(\.symbol)).count == CategoryStyle.all.count)
  }
}

#if canImport(AppKit)
  import AppKit

  @Suite("Symbols")
  struct SymbolTests {
    /// A misspelt symbol name shows nothing and gives no error.
    @Test(arguments: CategoryStyle.all.map(\.symbol))
    func exists(symbol: String) {
      #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil)
    }
  }
#endif
