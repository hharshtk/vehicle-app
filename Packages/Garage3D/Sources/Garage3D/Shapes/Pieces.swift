import simd

/// Small shapes that vehicles are put together from.
extension Mesh {
  /// A smooth piece around `center`, meshed with rays from there. `half` is half its size, so long pieces get even rays.
  static func molded(_ solid: Solid, center: Point3, half: Point3, rows: Int = 24, columns: Int = 40) -> Mesh {
    grid(rows: rows, columns: columns) { row, column in
      let (down, turn) = (Float(row) / Float(rows) * .pi, Float(column) / Float(columns) * 2 * .pi)
      let direction = normalize(Point3(sin(down) * sin(turn), cos(down), sin(down) * cos(turn)) * half)
      let point = solid.surface(from: center, toward: direction)
      return (point, solid.normal(at: point))
    }.withoutEmptyTriangles
  }

  /// A flat block with rounded corners and edges, facing +z.
  static func block(half: Point3, round: Float) -> Mesh {
    let solid = Solid { point in
      let beyond = abs(point) - half + round
      return length(max(beyond, Point3.zero)) + min(max(beyond.x, beyond.y, beyond.z), 0) - round
    }
    return molded(solid, center: .zero, half: half, rows: 12, columns: 24)
  }

  /// A piece drawn from the side as (z, y) corners, as wide as `width` to each side.
  /// - Parameters:
  ///   - corner: How round the corners of the drawing are.
  ///   - edge: How round the edges across the vehicle are.
  static func panel(_ side: [(Float, Float)], width: Float, corner: Float, edge: Float) -> Mesh {
    let points = side.map { Point2($0.0, $0.1) }
    let outline = Outline.polygon(points, round: corner)
    let solid = Solid { point in both(outline(Point2(point.z, point.y)), abs(point.x) - width, round: edge) }
    let low = points.reduce(points[0]) { min($0, $1) }
    let high = points.reduce(points[0]) { max($0, $1) }
    let middle = points.reduce(Point2.zero, +) / Float(points.count)
    return molded(
      solid, center: [0, middle.y, middle.x], half: [width, (high.y - low.y) / 2, (high.x - low.x) / 2], rows: 30, columns: 48)
  }

  /// A curved sheet that follows a line drawn from the side as (z, y, half width), with rounded edges and ends.
  static func sweep(_ line: [(Float, Float, Float)], thickness: Float) -> Mesh {
    let points = line.map { Point3($0.0, $0.1, $0.2) }
    let parts = points.count - 1
    /// A smooth curve through the points, from 0 at the start to 1 at the end.
    func curve(_ share: Float) -> Point3 {
      let place = simd_clamp(share, 0, 1) * Float(parts)
      let index = min(Int(place), parts - 1)
      let t = place - Float(index)
      let (a, b) = (points[max(index - 1, 0)], points[index])
      let (c, d) = (points[index + 1], points[min(index + 2, parts)])
      let linear = (c - a) * t
      let square = (a * 2 - b * 5 + c * 4 - d) * (t * t)
      let cube = (b * 3 - a - c * 3 + d) * (t * t * t)
      return (b * 2 + linear + square + cube) * 0.5
    }
    let (steps, ends, around) = (28, 6, 36)
    return grid(rows: steps + 2 * ends, columns: around) { row, column in
      let share = simd_clamp(Float(row - ends) / Float(steps), 0, 1)
      // Below zero before the start, above zero after the end.
      let beyond = row < ends ? Float(row - ends) / Float(ends) : row > ends + steps ? Float(row - ends - steps) / Float(ends) : 0
      let here = curve(share)
      let ahead = curve(share + 0.01) - curve(share - 0.01)
      let tangent = normalize(Point2(ahead.x, ahead.y))
      let normal = Point2(-tangent.y, tangent.x)
      let angle = Float(column) / Float(around) * 2 * .pi
      let (c, s) = (cos(angle), sin(angle))
      let size = max(cos(beyond * .pi / 2), 0.02)
      let across = copysign(pow(abs(c), 0.4), c) * here.z * (0.85 + 0.15 * size)
      let out = copysign(pow(abs(s), 0.6), s) * thickness * size
      let along = sin(beyond * .pi / 2) * thickness
      let position = Point3(across * max(size, 0.6), here.y + normal.y * out + tangent.y * along, here.x + normal.x * out + tangent.x * along)
      let sideways = copysign(pow(abs(c), 1.6), c) / here.z
      let outwards = copysign(pow(abs(s), 1.4), s) / thickness
      let side = normalize(Point3(sideways, normal.y * outwards, normal.x * outwards))
      let end = Point3(0, tangent.y, tangent.x) * (beyond < 0 ? -1 : 1)
      return (position, normalize(side * (1 - abs(beyond)) + end * abs(beyond)))
    }.withoutEmptyTriangles.wound
  }

  /// A round bar through these points, with rounded joints and ends.
  static func tube(_ points: [Point3], radius: Float, segments: Int = 12) -> Mesh {
    var mesh = Mesh()
    for (start, end) in zip(points, points.dropFirst()) {
      let long = distance(start, end)
      let direction = (end - start) / long
      let turn = direction.x < -0.999 ? simd_quatf(angle: .pi, axis: [0, 1, 0]) : simd_quatf(from: [1, 0, 0], to: direction)
      mesh.append(turned([Point2(0, radius), Point2(long, radius)], segments: segments).turned(turn).moved(by: start))
    }
    for point in points { mesh.append(ball(point, Point3(repeating: radius), rows: 6, columns: segments)) }
    return mesh.withoutEmptyTriangles
  }

  /// A mudguard over a wheel, with both of its sides.
  /// - Parameter angles: In degrees. 0 points forward and 90 up.
  static func mudguard(over axle: Point3, radius: Float, angles: ClosedRange<Float>, width: Float) -> Mesh {
    func sheet(_ radius: Float, facing: Float) -> Mesh {
      grid(rows: 24, columns: 10) { row, column in
        let angle = (angles.lowerBound + (angles.upperBound - angles.lowerBound) * Float(row) / 24) * .pi / 180
        let across = Float(column) / 5 - 1
        let out = radius - 0.035 * pow(across, 4)
        let normal = normalize(Point3(0.8 * pow(across, 3), sin(angle), cos(angle)))
        return (axle + Point3(across * width, out * sin(angle), out * cos(angle)), normal * facing)
      }.wound
    }
    return sheet(radius, facing: 1) + sheet(radius - 0.012, facing: -1)
  }

  /// Each triangle turned so it faces the way its normals point.
  var wound: Mesh {
    var copy = self
    for start in stride(from: 0, to: triangles.count, by: 3) {
      let index = (0..<3).map { Int(triangles[start + $0]) }
      let face = cross(positions[index[1]] - positions[index[0]], positions[index[2]] - positions[index[0]])
      if dot(face, index.reduce(Point3.zero) { $0 + normals[$1] }) < 0 { copy.triangles.swapAt(start + 1, start + 2) }
    }
    return copy
  }
}
