import SwiftUI

/// The only animation curves in the app.
public enum Motion: String, CaseIterable, Sendable {
  /// Buttons, toggles, selection.
  case tap
  /// Sheets, layout changes, navigation.
  case move
  /// Rewards only.
  case play
  /// Numbers and gauges.
  case count
  /// The vehicle coming forward in the garage, and going back.
  case stage

  /// Base timing for coordinated events and fades. Springs include a short settling period.
  public var duration: TimeInterval {
    switch self {
    case .tap: 0.20
    case .move: 0.35
    case .play: 0.50
    case .count: 0.60
    case .stage: 0.55
    }
  }

  /// Carries on at the speed of a finger that lets go.
  /// - Parameter velocity: That speed as a share of the way still to go, per second.
  public func animation(reduceMotion: Bool, velocity: Double) -> Animation {
    reduceMotion ? animation(reduceMotion: true) : .interpolatingSpring(duration: duration, bounce: 0, initialVelocity: velocity)
  }

  /// - Parameter reduceMotion: Pass the environment's `accessibilityReduceMotion`. The result is a
  ///   plain fade, so also swap movement for opacity where it is used.
  public func animation(reduceMotion: Bool) -> Animation {
    if reduceMotion { return .easeInOut(duration: min(duration, 0.25)) }
    return switch self {
    case .tap: .spring(duration: 0.30, bounce: 0.12)
    case .move: .spring(duration: 0.45, bounce: 0.04)
    case .play: .bouncy(duration: duration)
    case .count: .easeOut(duration: duration)
    case .stage: .spring(duration: duration, bounce: 0.14)
    }
  }
}
