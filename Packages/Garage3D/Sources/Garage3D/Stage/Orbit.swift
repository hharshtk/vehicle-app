import Foundation
import simd

/// Where the camera is on its path around the vehicle. It can never go below the floor or into the body.
public struct Orbit: Equatable, Sendable {
  /// 0 looks at the front, a quarter turn looks at the vehicle's left side, half a turn at the back.
  public var yaw: Float
  /// How high the camera is, as an angle above the floor.
  public private(set) var pitch: Float
  /// 1 shows the whole vehicle, 2 is twice as close.
  public private(set) var zoom: Float

  public static let pitchRange: ClosedRange<Float> = 0.035...1.05
  public static let zoomRange: ClosedRange<Float> = 1...2.4
  /// Three quarters from the front, slightly above the bumper.
  public static let hero = Orbit(yaw: -0.62, pitch: 0.16, zoom: 1)
  /// The same view from the other side. `hero` has the front pointing right, so its mirror has it pointing left.
  public var mirrored: Orbit { Orbit(yaw: -yaw, pitch: pitch, zoom: zoom) }

  public init(yaw: Float, pitch: Float, zoom: Float) {
    self.yaw = yaw.isFinite ? yaw : 0
    self.pitch = Self.clamp(pitch, Self.pitchRange)
    self.zoom = Self.clamp(zoom, Self.zoomRange)
  }

  public mutating func turn(yaw: Float, pitch: Float) { self = Orbit(yaw: self.yaw + yaw, pitch: self.pitch + pitch, zoom: zoom) }

  public mutating func zoom(to zoom: Float) { self = Orbit(yaw: yaw, pitch: pitch, zoom: zoom) }

  private static func clamp(_ value: Float, _ range: ClosedRange<Float>) -> Float {
    value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : range.lowerBound
  }

  /// The same view, less than half a turn away from `other`, so a reset takes the short way round.
  func nearest(to other: Orbit) -> Orbit {
    Orbit(yaw: yaw + ((other.yaw - yaw) / (2 * .pi)).rounded() * 2 * .pi, pitch: pitch, zoom: zoom)
  }

  func isClose(to other: Orbit) -> Bool {
    abs(yaw - other.yaw) < 0.0008 && abs(pitch - other.pitch) < 0.0008 && abs(zoom - other.zoom) < 0.0008
  }

  // MARK: What someone sees

  public enum Side: Int, CaseIterable, Sendable { case front, frontLeft, left, rearLeft, rear, rearRight, right, frontRight }

  /// The side of the vehicle that faces the viewer. Left and right are the driver's.
  public var side: Side {
    let eighth = Int((yaw / (.pi / 4)).rounded())
    return Side(rawValue: ((eighth % 8) + 8) % 8)!
  }
}

/// A camera with a long lens, and the maths to find a point of the vehicle on screen.
struct Lens: Equatable, Sendable {
  /// Vertical.
  static let fieldOfView: Float = 21 * .pi / 180
  let position: Point3
  let target: Point3
  /// Width ÷ height.
  let aspect: Float

  /// - Parameters:
  ///   - size: Length, height and width of what has to fit.
  ///   - floor: Where the ground under the vehicle is, as a share of the height of the view from the top.
  init(_ orbit: Orbit, size: Point3, aspect: Float, floor: Float = 0.70) {
    self.aspect = aspect
    let half = tan(Self.fieldOfView / 2)
    // Far enough for the vehicle from any side, so turning it never changes its size.
    let across = length(Point2(size.x, size.z)) * 0.50
    let distance = max(across / (half * min(aspect, 1.9)), size.y * 0.95 / half)
    // Closer than this, the camera would touch the body.
    let nearest = length(size) / 2 + 0.35
    let away = max(distance / orbit.zoom, nearest)
    // From afar the vehicle stands on the stage's floor line. Up close it is centred.
    let visible = away * half * 2
    let share = simd_clamp((orbit.zoom - 1) / 0.6, 0, 1)
    let standing = visible * (floor - 0.5)
    target = Point3(0, standing + (size.y * 0.46 - standing) * share, 0)
    let direction = Point3(sin(orbit.yaw) * cos(orbit.pitch), sin(orbit.pitch), cos(orbit.yaw) * cos(orbit.pitch))
    position = target + direction * away
  }

  /// Where a point appears, from 0 to 1 across and down. `nil` behind the camera.
  func project(_ point: Point3) -> Point2? {
    let forward = normalize(target - position)
    let right = normalize(cross(forward, [0, 1, 0]))
    let up = cross(right, forward)
    let offset = point - position
    let depth = dot(offset, forward)
    guard depth > 0.01 else { return nil }
    let half = tan(Self.fieldOfView / 2)
    return Point2(0.5 + dot(offset, right) / (depth * half * aspect * 2), 0.5 - dot(offset, up) / (depth * half * 2))
  }

  /// Whether a point on screen is on the plate, or close to it when the plate looks small.
  func covers(_ plate: PlateMount, point: Point2, slack: Point2) -> Bool {
    guard faces(plate) else { return false }
    let corners = plate.corners.compactMap(project)
    guard corners.count == 4 else { return false }
    let low = corners.reduce(corners[0]) { min($0, $1) }
    let high = corners.reduce(corners[0]) { max($0, $1) }
    let (center, half) = ((low + high) / 2, max((high - low) / 2, slack))
    let away = abs(point - center)
    return away.x <= half.x && away.y <= half.y
  }

  /// Whether the front of a plate can be seen from here.
  func faces(_ plate: PlateMount) -> Bool { dot(normalize(position - plate.center), plate.facing) > 0.12 }
}
