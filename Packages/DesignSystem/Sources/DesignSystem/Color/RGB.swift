import Foundation

/// An sRGB colour with the contrast maths the design rules need.
public struct RGB: Hashable, Sendable {
  public let red: Double
  public let green: Double
  public let blue: Double

  public init(red: Double, green: Double, blue: Double) {
    self.red = red
    self.green = green
    self.blue = blue
  }

  /// Reads `#RRGGBB`.
  public init?(hex: String) {
    let digits = hex.hasPrefix("#") ? hex.dropFirst() : hex[...]
    guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
    self.init(value)
  }

  /// Reads `0xRRGGBB`.
  init(_ value: UInt32) {
    self.init(
      red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
  }

  public var hex: String {
    let parts = [red, green, blue].map { Int((min(max($0, 0), 1) * 255).rounded()) }
    return String(format: "#%02X%02X%02X", parts[0], parts[1], parts[2])
  }

  private var linear: (Double, Double, Double) {
    func decode(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
    return (decode(red), decode(green), decode(blue))
  }

  private var luminance: Double {
    let (r, g, b) = linear
    return 0.2126 * r + 0.7152 * g + 0.0722 * b
  }

  /// WCAG contrast ratio, from 1 to 21.
  public func contrast(with other: RGB) -> Double {
    let (high, low) = (max(luminance, other.luminance), min(luminance, other.luminance))
    return (high + 0.05) / (low + 0.05)
  }

  // OKLCH keeps the hue steady while the lightness changes, unlike HSL.

  struct OKLCH {
    var lightness: Double
    var chroma: Double
    var hue: Double
  }

  var oklch: OKLCH {
    let (r, g, b) = linear
    let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
    let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
    let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
    let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
    let bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
    return OKLCH(
      lightness: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, chroma: hypot(a, bb), hue: atan2(bb, a))
  }

  /// `nil` when sRGB cannot show the colour.
  private init?(exactly color: OKLCH) {
    let (a, b) = (color.chroma * cos(color.hue), color.chroma * sin(color.hue))
    let l = pow(color.lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
    let m = pow(color.lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
    let s = pow(color.lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
    let channels = [
      4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
      -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
      -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
    ]
    guard channels.allSatisfy({ (-0.0005...1.0005).contains($0) }) else { return nil }
    let encoded = channels.map { channel in
      let value = min(max(channel, 0), 1)
      return value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055
    }
    self.init(red: encoded[0], green: encoded[1], blue: encoded[2])
  }

  /// Gives up some chroma when sRGB cannot show the colour at this lightness.
  init(_ color: OKLCH) {
    var color = color
    while color.chroma > 0.001 {
      if let rgb = RGB(exactly: color) {
        self = rgb
        return
      }
      color.chroma *= 0.97
    }
    let gray = RGB(exactly: OKLCH(lightness: min(max(color.lightness, 0), 1), chroma: 0, hue: 0))
    self = gray ?? RGB(red: 0, green: 0, blue: 0)
  }
}
