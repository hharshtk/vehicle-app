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

/// The colours from the brief. Text colours reach 4.5:1 on both background and card.
public enum Palette {
  public static let background = ThemeColor(0xEEF0F2, 0x0E1116)
  public static let card = ThemeColor(0xFFFFFF, 0x1A1F27)
  public static let text = ThemeColor(0x14181F, 0xF2F4F7)
  public static let secondaryText = ThemeColor(0x55606E, 0xA3AEBD)
  public static let energy = ThemeColor(0xA84B08, 0xFBBF24)
  /// Fuel in a tank. The text colour above looks like mud over a large area. Never use this for text.
  static let liquid = ThemeColor(0xF0A11E, 0xFBBF24)
  public static let service = ThemeColor(0x1D4ED8, 0x7AA2FF)
  public static let documents = ThemeColor(0x6D28D9, 0xB79CFF)
  public static let cleaning = ThemeColor(0x0F6E68, 0x4FD1C5)
  public static let accessories = ThemeColor(0xBE185D, 0xFF8FB8)
  public static let overdue = ThemeColor(0xB91C1C, 0xFF8A80)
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
