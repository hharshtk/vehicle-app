import SwiftUI

extension Path {
  /// Reads the drawing commands `M L C Q Z` with absolute coordinates, as vector tools export them.
  init(svg commands: StaticString) {
    self.init()
    var numbers: [CGFloat] = []
    var command: Character = "M"

    func point(_ index: Int) -> CGPoint { CGPoint(x: numbers[index * 2], y: numbers[index * 2 + 1]) }

    for token in "\(commands)".split(whereSeparator: { $0 == " " || $0 == "\n" }) {
      if let letter = token.first, letter.isLetter {
        command = letter
        if letter == "Z" { closeSubpath() }
        continue
      }
      guard let number = Double(token) else { preconditionFailure("Not a path: \(token)") }
      numbers.append(number)
      switch (command, numbers.count) {
      case ("M", 2): move(to: point(0))
      case ("L", 2): addLine(to: point(0))
      case ("Q", 4): addQuadCurve(to: point(1), control: point(0))
      case ("C", 6): addCurve(to: point(2), control1: point(0), control2: point(1))
      default: continue
      }
      numbers.removeAll(keepingCapacity: true)
    }
  }

  static func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
  }
}
