import SwiftUI

#if canImport(UIKit)
  import UIKit
#elseif canImport(AppKit)
  import AppKit
#endif

/// A colour with a light and a dark version.
public struct ThemeColor: Hashable, Sendable {
  public let light: RGB
  public let dark: RGB

  public init(light: RGB, dark: RGB) {
    self.light = light
    self.dark = dark
  }

  init(_ light: UInt32, _ dark: UInt32) { self.init(light: RGB(light), dark: RGB(dark)) }

  /// Follows light and dark mode on its own.
  public var color: Color {
    #if canImport(UIKit)
      Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light) })
    #else
      Color(
        nsColor: NSColor(name: nil) {
          $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(dark) : NSColor(light)
        })
    #endif
  }
}

#if canImport(UIKit)
  extension UIColor {
    fileprivate convenience init(_ rgb: RGB) { self.init(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1) }
  }
#else
  extension NSColor {
    fileprivate convenience init(_ rgb: RGB) { self.init(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1) }
  }
#endif

public enum Palette {
  public static let canvas = ThemeColor(0xF3F4F5, 0x0A0B0C)
  public static let surface = ThemeColor(0xFFFFFF, 0x151719)
  public static let raised = ThemeColor(0xE9EBED, 0x1F2225)
  public static let hairline = ThemeColor(0x000000, 0xFFFFFF).color.opacity(0.08)
  public static let textPrimary = ThemeColor(0x121416, 0xF5F6F7)
  public static let textSecondary = ThemeColor(0x565C63, 0xA3A8AE)
  public static let data = ThemeColor(0x0B68B8, 0x8CCBFF)
  /// Everything in a chart next to the one item in `data`. At least 3:1 on the canvas.
  public static let quietData = ThemeColor(0x888D92, 0x5E6165)
  public static let good = ThemeColor(0x11703F, 0x5FD39A)
  public static let warning = ThemeColor(0x8A5300, 0xFFB84D)
  public static let critical = ThemeColor(0xC22F22, 0xFF6B5E)

  // What a row of the journey is about. Each has one meaning, and a symbol and words that say the same.
  /// Fill-ups and charges.
  public static let fuel = ThemeColor(0xB0480B, 0xFFA05C)
  /// Driving.
  public static let distance = data
  /// Everything else that was paid for.
  public static let expense = ThemeColor(0x7446B8, 0xC4A5FF)

  /// How much of its colour a quiet surface takes.
  public static let tint = 0.07

  // Existing components share the same semantic colours.
  public static let background = canvas
  public static let card = surface
  public static let text = textPrimary
  public static let secondaryText = textSecondary
  public static let overdue = critical
  public static let energy = textSecondary
  public static let service = textSecondary
  public static let documents = textSecondary
  public static let cleaning = textSecondary
  public static let accessories = textSecondary
}

/// The app's accent, taken from the vehicle's paint.
public enum Accent {
  static let minimumContrast = 4.5
  /// Below this, paint reads as white, silver, grey or black.
  static let minimumChroma = 0.035

  /// Changes only the lightness, until it is readable on both card and background.
  /// Paint without a clear hue uses the text colour.
  public static func color(forPaint paint: RGB) -> ThemeColor {
    guard paint.oklch.chroma >= minimumChroma else { return Palette.text }
    return ThemeColor(
      light: adjust(paint, step: -0.005, on: [Palette.card.light, Palette.background.light]) ?? Palette.text.light,
      dark: adjust(paint, step: 0.005, on: [Palette.card.dark, Palette.background.dark]) ?? Palette.text.dark)
  }

  private static func adjust(_ paint: RGB, step: Double, on surfaces: [RGB]) -> RGB? {
    var candidate = paint
    var color = paint.oklch
    while (0...1).contains(color.lightness) {
      if surfaces.allSatisfy({ candidate.contrast(with: $0) >= minimumContrast }) { return candidate }
      color.lightness += step
      candidate = RGB(color)
    }
    return nil
  }
}

/// Paints offered when adding a vehicle. An owner can also pick any other colour.
public enum Paint: String, CaseIterable, Sendable {
  case white, silver, gray, black, red, maroon, orange, yellow, green, teal, blue, navy, brown, beige

  public var rgb: RGB {
    switch self {
    case .white: RGB(0xF4F5F6)
    case .silver: RGB(0xC3C7CC)
    case .gray: RGB(0x6E747C)
    case .black: RGB(0x16181B)
    case .red: RGB(0xC1121F)
    case .maroon: RGB(0x6A1B2A)
    case .orange: RGB(0xE8641B)
    case .yellow: RGB(0xF2C230)
    case .green: RGB(0x2F6B3C)
    case .teal: RGB(0x1D7F86)
    case .blue: RGB(0x2563C9)
    case .navy: RGB(0x1C2E57)
    case .brown: RGB(0x6B4A32)
    case .beige: RGB(0xCDBB97)
    }
  }

  public var accent: ThemeColor { Accent.color(forPaint: rgb) }
}
