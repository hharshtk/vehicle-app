import SwiftUI

/// Liquid up to a level, with a flat surface.
struct Liquid: View {
  let level: Double
  let color: Color

  var body: some View {
    LiquidShape(level: level, wave: 0, phase: 0, tilt: 0).fill(color)
  }
}

struct LiquidShape: Shape {
  var level: Double
  /// Height of the ripple as a share of the tank.
  var wave: Double
  var phase: Double
  /// Slope of the surface, from -1 to 1.
  var tilt: Double

  var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
    get { .init(level, .init(wave, tilt)) }
    set { (level, wave, tilt) = (newValue.first, newValue.second.first, newValue.second.second) }
  }

  func path(in rect: CGRect) -> Path {
    guard level > 0.001 else { return Path() }
    let surface = rect.maxY - rect.height * level
    return Path { path in
      path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
      let steps = 24
      for step in 0...steps {
        let share = Double(step) / Double(steps)
        let ripple = sin(share * .pi * 2.4 + phase) * wave * rect.height
        let slope = (share - 0.5) * tilt * rect.width * 0.5
        path.addLine(to: CGPoint(x: rect.minX + rect.width * share, y: surface + ripple + slope))
      }
      path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
      path.closeSubpath()
    }
  }
}
