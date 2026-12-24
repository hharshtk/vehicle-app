import DesignSystem
import Observation
import SwiftUI

/// The headlights of the vehicle on stage. They answer when a fill-up is saved, and when a new vehicle arrives.
@MainActor @Observable
final class StageLights {
  /// 0 is off, 1 is full beam.
  private(set) var level = 0.0

  /// Stays on until the garage has taken over the stage.
  func turnOn() {
    withAnimation(Motion.count.animation(reduceMotion: false)) { level = 1 }
  }

  func turnOff() {
    guard level > 0 else { return }
    withAnimation(Motion.count.animation(reduceMotion: false)) { level = 0 }
  }

  /// On once, then off.
  func flash() {
    withAnimation(.easeOut(duration: Motion.tap.duration)) {
      level = 1
    } completion: {
      self.turnOff()
    }
  }
}
