import SwiftUI
import UIKit

/// A finger moving sideways on a page that scrolls up and down. A drag that starts up or down is left to the page, and
/// once a sideways one has begun, the button under the finger lets go.
struct SidewaysPan: UIGestureRecognizerRepresentable {
  let isEnabled: Bool
  let began: () -> Void
  /// How far the finger has gone, to the right of the screen.
  let moved: (CGFloat) -> Void
  /// How far it went, and how fast it was going when it let go.
  let ended: (_ distance: CGFloat, _ velocity: CGFloat) -> Void

  func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

  func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
    let pan = UIPanGestureRecognizer()
    pan.maximumNumberOfTouches = 1
    pan.delegate = context.coordinator
    pan.isEnabled = isEnabled
    return pan
  }

  func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
    pan.isEnabled = isEnabled
  }

  func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
    // Measured on the screen, because the page moves with the finger.
    let distance = pan.translation(in: nil).x
    switch pan.state {
    case .began:
      began()
      moved(distance)
    case .changed: moved(distance)
    case .ended: ended(distance, pan.velocity(in: nil).x)
    case .cancelled, .failed: ended(0, 0)
    default: break
    }
  }

  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
      guard let pan = gesture as? UIPanGestureRecognizer else { return true }
      let speed = pan.velocity(in: nil)
      return abs(speed.x) > abs(speed.y)
    }
  }
}
