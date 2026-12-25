import DesignSystem
import SwiftUI
import VehicleCore

/// How a vehicle looks: everything that makes it the owner's own.
public struct VehicleLook: Equatable, Sendable {
  public var type: BodyType
  public var paint: RGB
  /// What the plates say. It is drawn on the model and goes nowhere else.
  public var plate: String
  /// 0 is clean. Only the drawing shows it so far.
  public var dust: Double

  public init(type: BodyType, paint: RGB, plate: String = "", dust: Double = 0) {
    self.type = type
    self.paint = paint
    self.plate = plate
    self.dust = dust
  }
}

/// A way to show a vehicle. The 3D model is one, and the drawing that stands in for it is the other.
@MainActor
public protocol VehicleStage: View {
  static func canShow(_ type: BodyType) -> Bool
  /// - Parameter headlights: 0 is off, 1 is full beam.
  init(_ look: VehicleLook, headlights: Double, control: StageControl)
}

/// What fingers can do with the vehicle.
public enum StageTouch: Sendable {
  /// Next to content that takes the drags, such as a page that is swiped: only a tap on the vehicle.
  case tapOnly
  /// Next to other content: a sideways drag turns it, and only the vehicle itself takes touches.
  case glance
  /// On a page that scrolls: a sideways drag turns it, and a pinch comes closer.
  case page
  /// With the screen to itself: drags in every direction turn it.
  case free
}

/// Turns the vehicle from outside the stage, for buttons and VoiceOver, and tells what is in view.
@MainActor @Observable
public final class StageControl {
  /// Whether the 3D model is on screen.
  public internal(set) var isReady = false
  /// The side that faces the viewer.
  public internal(set) var side = Orbit.hero.side

  enum Request { case turn(Int), reset }
  /// The stage picks it up. Nothing happens while there is only a drawing.
  @ObservationIgnored var send: ((Request) -> Void)?

  public init() {}

  /// Walks around the vehicle in eighths of a turn. Positive goes to the viewer's right.
  public func turn(by eighths: Int) { send?(.turn(eighths)) }

  /// Back to where every vehicle starts.
  public func reset() { send?(.reset) }
}
