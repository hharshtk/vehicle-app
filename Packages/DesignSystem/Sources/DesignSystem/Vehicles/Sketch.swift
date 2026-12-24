import SwiftUI

/// A list of drawing steps, so a vehicle is described once and drawn in any paint.
struct Sketch: Sendable {
  private indirect enum Step: Sendable {
    case fill(Path, VehicleInk.Role)
    case line(Path, width: CGFloat, VehicleInk.Role, opacity: Double)
    case inside(Path, Sketch)
  }

  private var steps: [Step] = []

  init(_ build: (inout Sketch) -> Void = { _ in }) { build(&self) }

  mutating func fill(_ path: Path, _ role: VehicleInk.Role) { steps.append(.fill(path, role)) }

  mutating func line(_ path: Path, _ width: CGFloat, _ role: VehicleInk.Role, opacity: Double = 1) {
    steps.append(.line(path, width: width, role, opacity: opacity))
  }

  /// Draws the steps only where the path is filled.
  mutating func inside(_ path: Path, _ build: (inout Sketch) -> Void) { steps.append(.inside(path, Sketch(build))) }

  mutating func add(_ other: Sketch) { steps += other.steps }

  func draw(in context: GraphicsContext, _ ink: VehicleInk) {
    for step in steps {
      switch step {
      case .fill(let path, let role): context.fill(path, with: .color(ink.color(role)))
      case .line(let path, let width, let role, let opacity):
        context.stroke(
          path, with: .color(ink.color(role).opacity(opacity)),
          style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
      case .inside(let path, let sketch):
        var clipped = context
        clipped.clip(to: path)
        sketch.draw(in: clipped, ink)
      }
    }
  }
}
