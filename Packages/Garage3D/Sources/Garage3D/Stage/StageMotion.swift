import DesignSystem
import Foundation

/// Everything that moves on stage, one step at a time. It says when nothing moves any more, so drawing can stop.
struct StageMotion: Equatable, Sendable {
  private(set) var orbit: Orbit
  private(set) var paint: RGB
  private(set) var headlights = 0.0
  /// How far the vehicle still is from its place.
  private(set) var distance: Float = 0

  private var destination: Orbit?
  private var spin = SIMD2<Float>.zero
  private var paintFrom: RGB
  private var paintTo: RGB
  private var paintShare = 1.0
  private var headlightsTo = 0.0
  private var arrival: Double?

  init(paint: RGB, orbit: Orbit = .hero) {
    self.paint = paint
    self.orbit = orbit
    (paintFrom, paintTo) = (paint, paint)
  }

  var isMoving: Bool { destination != nil || spin != .zero || paintShare < 1 || headlights != headlightsTo || arrival != nil }

  // MARK: The finger

  /// A finger takes over from anything the camera was doing.
  mutating func hold() { (destination, spin) = (nil, .zero) }

  mutating func turn(yaw: Float, pitch: Float) {
    hold()
    orbit.turn(yaw: yaw, pitch: pitch)
  }

  mutating func zoom(to zoom: Float) {
    hold()
    orbit.zoom(to: zoom)
  }

  /// Lets go of the vehicle while it still turns, in radians per second.
  mutating func release(yaw: Float, pitch: Float) {
    let speed = SIMD2(min(max(yaw, -7), 7), min(max(pitch, -3), 3))
    spin = abs(speed.x) + abs(speed.y) > 0.25 ? speed : .zero
  }

  mutating func move(to orbit: Orbit) { (spin, destination) = (.zero, orbit.nearest(to: self.orbit)) }

  /// The next eighth of a turn, counted from where the camera is going.
  mutating func step(_ eighths: Int) {
    let from = destination ?? orbit
    let eighth = Float.pi / 4
    move(to: Orbit(yaw: ((from.yaw / eighth).rounded() + Float(eighths)) * eighth, pitch: from.pitch, zoom: from.zoom))
  }

  // MARK: The vehicle

  mutating func repaint(_ color: RGB) {
    guard color != paintTo else { return }
    (paintFrom, paintTo, paintShare) = (paint, color, 0)
  }

  mutating func light(_ level: Double) { headlightsTo = level }

  /// The vehicle rolls to its place from behind.
  mutating func arrive() {
    arrival = 0
    distance = Self.start
  }

  private static let start: Float = -1.5
  static let arrivalTime = 0.9

  // MARK: Time

  /// Moves everything on by a moment.
  mutating func advance(_ seconds: Double) {
    let step = min(max(seconds, 0), 0.05)
    if let destination {
      let share = Float(1 - exp(-step * 9))
      orbit = Orbit(
        yaw: orbit.yaw + (destination.yaw - orbit.yaw) * share, pitch: orbit.pitch + (destination.pitch - orbit.pitch) * share,
        zoom: orbit.zoom + (destination.zoom - orbit.zoom) * share)
      if orbit.isClose(to: destination) { (orbit, self.destination) = (destination, nil) }
    } else if spin != .zero {
      orbit.turn(yaw: spin.x * Float(step), pitch: spin.y * Float(step))
      spin *= Float(exp(-step * 3.4))
      if abs(spin.x) + abs(spin.y) < 0.02 { spin = .zero }
    }
    if paintShare < 1 {
      paintShare = min(1, paintShare + step / Motion.count.duration)
      paint = paintShare == 1 ? paintTo : paintFrom.mixed(with: paintTo, share: paintShare)
    }
    if headlights != headlightsTo {
      let change = step / (headlightsTo > headlights ? 0.15 : Motion.count.duration)
      headlights = headlightsTo > headlights ? min(headlightsTo, headlights + change) : max(headlightsTo, headlights - change)
    }
    if let time = arrival {
      let next = time + step
      let left = Float(max(0, 1 - next / Self.arrivalTime))
      distance = Self.start * left * left * left
      arrival = left == 0 ? nil : next
    }
  }

  /// Goes straight to the end, for Reduce Motion and Low Power Mode.
  mutating func finish() {
    if let destination { orbit = destination }
    (destination, spin, arrival, distance) = (nil, .zero, nil, 0)
    (paint, paintShare, headlights) = (paintTo, 1, headlightsTo)
  }
}

extension RGB {
  fileprivate func mixed(with other: RGB, share: Double) -> RGB {
    RGB(red: red + (other.red - red) * share, green: green + (other.green - green) * share, blue: blue + (other.blue - blue) * share)
  }
}
