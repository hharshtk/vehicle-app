import simd

extension VehicleParts.Wheel {
  /// A soft tyre around a five-spoke rim. It turns around the x axis, and its outside faces +x.
  static func fiveSpoke(axle: Point3, radius: Float, width: Float) -> Self {
    let (rimRadius, half) = (radius * 0.70, width / 2)
    let shoulder = radius * 0.13
    var tyre: [Point2] = [Point2(-half * 0.80, rimRadius * 0.97)]
    // Rounded shoulders on both sides of a flat tread.
    for (side, turn) in [(Float(-1), 0..<7), (Float(1), 0..<7)] {
      for step in turn {
        let angle = Float(side < 0 ? step : 6 - step) / 6 * .pi / 2
        tyre.append(Point2(side * (half - shoulder + shoulder * cos(angle)), radius - shoulder + shoulder * sin(angle)))
      }
    }
    tyre.append(Point2(half * 0.80, rimRadius * 0.97))

    let lip: [Point2] = [
      Point2(half * 0.55, rimRadius * 0.90), Point2(half * 0.80, rimRadius * 0.915), Point2(half * 0.87, rimRadius * 0.94),
      Point2(half * 0.88, rimRadius * 0.97), Point2(half * 0.82, rimRadius * 1.0),
    ]
    // The face is a shallow dish that five windows are cut out of.
    let dish = Mesh.grid(rows: 5, columns: 70) { row, column in
      let (distance, angle) = (Float(row) / 5 * rimRadius * 0.93, Float(column) / 70 * 2 * .pi)
      let share = distance / (rimRadius * 0.93)
      let depth = half * (0.74 - 0.20 * share * share + 0.26 * pow(share, 6))
      let slope = half * (-0.40 * share + 1.56 * pow(share, 5)) / (rimRadius * 0.93)
      return (
        Point3(depth, distance * cos(angle), distance * sin(angle)), normalize(Point3(1, -slope * cos(angle), -slope * sin(angle)))
      )
    }.withoutEmptyTriangles.flipped.facingOut(along: [1, 0, 0])
    let window = Outline.polygon(
      [
        Point2(rimRadius * 0.30, -rimRadius * 0.10), Point2(rimRadius * 0.84, -rimRadius * 0.37), Point2(rimRadius * 0.90, 0),
        Point2(rimRadius * 0.84, rimRadius * 0.37), Point2(rimRadius * 0.30, rimRadius * 0.10),
      ], round: rimRadius * 0.075)
    let face = dish.cut { point in
      let sector = 2 * Float.pi / 5
      let around = atan2(point.z, point.y)
      let angle = around - (around / sector).rounded() * sector
      let distance = length(Point2(point.y, point.z))
      return window(Point2(distance * cos(angle), distance * sin(angle)))
    }
    let spokes = face.outside + Mesh.band(face.rim) { point, _ in point - Point3(half * 0.32, 0, 0) }
    let cap = Mesh.turned(
      [
        Point2(half * 0.70, rimRadius * 0.17), Point2(half * 0.80, rimRadius * 0.165), Point2(half * 0.83, rimRadius * 0.14),
        Point2(half * 0.84, 0.0005),
      ], segments: 28, sharpness: 0.6)
    let well = Mesh.turned([Point2(-half * 0.8, rimRadius * 0.95), Point2(half * 0.6, rimRadius * 0.93)], segments: 48).flipped.reversedNormals
    let back = Mesh.turned([Point2(half * 0.05, rimRadius * 0.95), Point2(half * 0.06, 0.0005)], segments: 48)
    let brake = Mesh.turned(
      [Point2(half * 0.10, rimRadius * 0.62), Point2(half * 0.24, rimRadius * 0.60), Point2(half * 0.25, rimRadius * 0.2)], segments: 48)
    // Closes the side that faces the car.
    let inner = Mesh.turned([Point2(-half * 0.78, 0.0005), Point2(-half * 0.80, rimRadius)], segments: 32)
    return Self(
      axle: axle, radius: radius,
      surfaces: [
        .rubber: Mesh.turned(tyre, segments: 48, sharpness: 0.5), .rim: spokes + Mesh.turned(lip, segments: 48, sharpness: 0.3).facingOut(along: [1, 0, 0]),
        .hub: cap.facingOut(along: [1, 0, 0]) + brake.facingOut(along: [1, 0, 0]), .gap: well + back.facingOut(along: [1, 0, 0]) + inner.facingOut(along: [-1, 0, 0]),
      ])
  }

  /// The wheel on the other side, with its face outwards.
  func mirrored() -> Self {
    Self(axle: axle * Point3(-1, 1, 1), radius: radius, surfaces: surfaces.mapValues(\.mirrored))
  }
}

extension VehicleParts.Wheel {
  /// The narrow wheel of a motorcycle or scooter, seen from both sides: a round tyre, a rim and six spokes.
  static func spoked(axle: Point3, radius: Float, width: Float) -> Self {
    let (rimRadius, half) = (radius * 0.70, width / 2)
    let shoulder = min(half * 0.95, radius * 0.22)
    var tyre: [Point2] = [Point2(-half * 0.70, rimRadius * 0.97)]
    for (side, turn) in [(Float(-1), 0..<9), (Float(1), 0..<9)] {
      for step in turn {
        let angle = Float(side < 0 ? step : 8 - step) / 8 * .pi / 2
        tyre.append(Point2(side * (half - shoulder + shoulder * cos(angle)), radius - shoulder + shoulder * sin(angle)))
      }
    }
    tyre.append(Point2(half * 0.70, rimRadius * 0.97))
    let ring: [Point2] = [
      Point2(-half * 0.55, rimRadius * 0.85), Point2(-half * 0.72, rimRadius * 0.93), Point2(-half * 0.60, rimRadius),
      Point2(half * 0.60, rimRadius), Point2(half * 0.72, rimRadius * 0.93), Point2(half * 0.55, rimRadius * 0.85),
      Point2(-half * 0.55, rimRadius * 0.85),
    ]
    var rim = Mesh.turned(ring, segments: 48, sharpness: 0.3)
    for spoke in 0..<6 {
      let angle = Float(spoke) / 6 * 2 * .pi
      rim.append(Mesh.tube([.zero, Point3(0, cos(angle), sin(angle)) * rimRadius * 0.87], radius: radius * 0.035, segments: 8))
    }
    var hub = Mesh.tube([[-half * 0.75, 0, 0], [half * 0.75, 0, 0]], radius: rimRadius * 0.17, segments: 24)
    // A brake disc behind the spokes.
    hub.append(Mesh.tube([[half * 0.28, 0, 0], [half * 0.34, 0, 0]], radius: rimRadius * 0.42, segments: 32))
    return Self(
      axle: axle, radius: radius, surfaces: [.rubber: Mesh.turned(tyre, segments: 48, sharpness: 0.5), .rim: rim, .hub: hub])
  }
}
