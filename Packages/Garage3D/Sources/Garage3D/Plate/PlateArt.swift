import CoreGraphics
import CoreText
import Foundation
import SwiftUI

/// Fits a registration on a plate, in any script and at any length.
struct PlateText {
  struct Line { let line: CTLine; let ink: CGRect }

  let lines: [Line]
  /// How much the lines shrink to fit. The type is measured at 100 points.
  let scale: CGFloat
  let size: CGSize

  /// Measures the ink instead of the font, because marks above and below letters differ between scripts.
  init?(_ registration: String, in size: CGSize) {
    let text = Self.clean(registration)
    guard !text.isEmpty else { return nil }
    self.size = size
    let single = Self.measure([text], in: size)
    var best = single
    // Long text gets a second line, when that makes the letters larger.
    if let halves = Self.halves(of: text) {
      let double = Self.measure(halves, in: size)
      if double.scale > single.scale * 1.15 { best = double }
    }
    guard best.scale.isFinite, best.scale > 0 else { return nil }
    (lines, scale) = best
  }

  static func clean(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

  static let lineGap: CGFloat = 0.16

  private static func measure(_ texts: [String], in size: CGSize) -> (lines: [Line], scale: CGFloat) {
    let lines = texts.map { text in
      // The system font brings its own fallbacks, so every script has letters.
      let base = CTFontCreateUIFontForLanguage(.emphasizedSystem, 100, nil) ?? CTFontCreateWithName("Helvetica-Bold" as CFString, 100, nil)
      let attributes = [
        kCTFontAttributeName: base, kCTForegroundColorFromContextAttributeName: true, kCTKernAttributeName: Self.isJoined(text) ? 0 : 3,
      ] as CFDictionary
      let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attributes))
      return Line(line: line, ink: CTLineGetBoundsWithOptions(line, .useGlyphPathBounds))
    }
    let width = lines.map(\.ink.width).max() ?? 0
    let heights = lines.reduce(0) { $0 + $1.ink.height }
    let height = heights * (1 + lineGap * CGFloat(lines.count - 1))
    guard width > 0, height > 0 else { return (lines, 0) }
    return (lines, min(size.width / width, size.height / height))
  }

  /// Letters of these scripts touch each other, so extra space would tear words apart.
  private static func isJoined(_ text: String) -> Bool {
    text.unicodeScalars.contains { (0x0590...0x109F).contains($0.value) || (0x1780...0x18AF).contains($0.value) }
  }

  /// Splits at the space closest to the middle, or between two letters when there is none.
  private static func halves(of text: String) -> [String]? {
    let letters = Array(text)
    guard letters.count > 7 else { return nil }
    let middle = Double(letters.count) / 2
    let spaces = letters.indices.filter { letters[$0] == " " && $0 > 0 && $0 < letters.count - 1 }
    if let space = spaces.min(by: { abs(Double($0) - middle) < abs(Double($1) - middle) }), abs(Double(space) - middle) < middle * 0.6 {
      return [String(letters[..<space]), String(letters[(space + 1)...])]
    }
    guard letters.count > 14, !isJoined(text) else { return nil }
    return [String(letters[..<(letters.count / 2)]), String(letters[(letters.count / 2)...])]
  }

  /// Where each line's ink goes, from the bottom left.
  var frames: [CGRect] {
    let heights = lines.map { $0.ink.height * scale }
    let gap = heights.reduce(0, +) * Self.lineGap
    var top = (size.height + heights.reduce(0, +) + gap * CGFloat(lines.count - 1)) / 2
    return zip(lines, heights).map { line, height in
      let width = line.ink.width * scale
      defer { top -= height + gap }
      return CGRect(x: (size.width - width) / 2, y: top - height, width: width, height: height)
    }
  }
}

/// The face of a number plate: plain white with a thin dark line, like no country's in particular.
enum PlateArt {
  /// Width ÷ height.
  static let aspect: CGFloat = 0.262 / 0.060

  static func image(_ registration: String, height: Int = 256) -> CGImage? {
    let size = CGSize(width: (CGFloat(height) * aspect).rounded(), height: CGFloat(height))
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: nil, width: Int(size.width), height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    let ink = CGColor(srgbRed: 0.07, green: 0.08, blue: 0.09, alpha: 1)
    context.setFillColor(CGColor(srgbRed: 0.95, green: 0.95, blue: 0.94, alpha: 1))
    context.fill(CGRect(origin: .zero, size: size))
    let border = size.height * 0.03
    let inset = size.height * 0.055
    context.setStrokeColor(ink)
    context.setLineWidth(border)
    context.addPath(CGPath(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset), cornerWidth: inset * 1.6, cornerHeight: inset * 1.6, transform: nil))
    context.strokePath()

    let area = CGRect(origin: .zero, size: size).insetBy(dx: size.height * 0.24, dy: size.height * 0.20)
    guard let text = PlateText(registration, in: area.size) else { return context.makeImage() }
    context.setFillColor(ink)
    for (line, frame) in zip(text.lines, text.frames) {
      context.saveGState()
      context.translateBy(x: area.minX + frame.minX - line.ink.minX * text.scale, y: area.minY + frame.minY - line.ink.minY * text.scale)
      context.scaleBy(x: text.scale, y: text.scale)
      context.textPosition = .zero
      CTLineDraw(line.line, context)
      context.restoreGState()
    }
    return context.makeImage()
  }
}

/// The plate on its own, for the screen where it is typed.
public struct PlatePicture: View {
  private let registration: String

  public init(registration: String) { self.registration = registration }

  public var body: some View {
    if let image = PlateArt.image(registration) {
      Image(decorative: image, scale: 1).resizable().aspectRatio(PlateArt.aspect, contentMode: .fit).clipShape(.rect(cornerRadius: 6))
    }
  }
}
