import simd

// Distances: below zero inside, above zero outside.

/// The larger of two distances with a rounded edge between them. Keeps what both shapes share.
func both(_ a: Float, _ b: Float, round: Float) -> Float {
  let near = max(round - abs(a - b), 0) / round
  return max(a, b) + near * near * round / 4
}

/// The smaller of two distances with a soft valley between them. Joins two shapes.
func either(_ a: Float, _ b: Float, round: Float) -> Float { -both(-a, -b, round: round) }

func smooth(_ low: Float, _ high: Float, _ value: Float) -> Float {
  let share = simd_clamp((value - low) / (high - low), 0, 1)
  return share * share * (3 - 2 * share)
}

func mix(_ a: Point3, _ b: Point3, t: Float) -> Point3 { a + (b - a) * t }

/// Flat outlines, drawn on the vehicle from the side, the front or above.
enum Outline {
  /// A polygon with rounded corners. The points are the corners before rounding.
  static func polygon(_ points: [Point2], round: Float) -> @Sendable (Point2) -> Float {
    let inner = shrink(points, by: round)
    return { distance(from: $0, to: inner) - round }
  }

  static func pill(_ center: Point2, _ half: Point2, round: Float) -> @Sendable (Point2) -> Float {
    { point in
      let beyond = abs(point - center) - half + round
      return length(max(beyond, Point2.zero)) + min(max(beyond.x, beyond.y), 0) - round
    }
  }

  /// Moves every side in, so that rounding brings it back to where it was drawn.
  private static func shrink(_ points: [Point2], by amount: Float) -> [Point2] {
    let area = points.indices.reduce(Float(0)) { sum, index in
      let (a, b) = (points[index], points[(index + 1) % points.count])
      return sum + a.x * b.y - b.x * a.y
    }
    let turn: Float = area > 0 ? 1 : -1
    return points.indices.map { index in
      let count = points.count
      let (before, point, after) = (points[(index + count - 1) % count], points[index], points[(index + 1) % count])
      let (a, b) = (normalize(point - before), normalize(after - point))
      let (first, second) = (Point2(-a.y, a.x) * turn, Point2(-b.y, b.x) * turn)
      return point + (first + second) * amount / (1 + dot(first, second))
    }
  }

  private static func distance(from point: Point2, to polygon: [Point2]) -> Float {
    var nearest = Float.infinity
    var inside = false
    for index in polygon.indices {
      let (a, b) = (polygon[index], polygon[(index + 1) % polygon.count])
      let (side, offset) = (b - a, point - a)
      nearest = min(nearest, length_squared(offset - side * simd_clamp(dot(offset, side) / length_squared(side), 0, 1)))
      if (a.y > point.y) != (b.y > point.y), point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
    }
    return nearest.squareRoot() * (inside ? -1 : 1)
  }
}

/// A closed, smooth surface described by one distance formula. Any point on it, and its normal, can be worked out exactly.
struct Solid: Sendable {
  let distance: @Sendable (Point3) -> Float

  /// - Parameter step: How far to look to each side. A longer look evens out tight bends.
  func normal(at point: Point3, within step: Float = 0.002) -> Point3 {
    func slope(_ axis: Point3) -> Float { distance(point + axis * step) - distance(point - axis * step) }
    return normalize(Point3(slope([1, 0, 0]), slope([0, 1, 0]), slope([0, 0, 1])))
  }

  /// Where a ray from inside leaves the solid.
  func surface(from start: Point3, toward direction: Point3, within reach: Float = 3) -> Point3 {
    var (inside, outside) = (Float(0), reach)
    for _ in 0..<22 {
      let middle = (inside + outside) / 2
      if distance(start + direction * middle) < 0 { inside = middle } else { outside = middle }
    }
    return start + direction * ((inside + outside) / 2)
  }

  /// Wraps the solid in a net thrown from a line along its length, with rounded ends.
  /// - Parameters:
  ///   - spine: Where that line starts and ends, and its height.
  ///   - around: Angles in a slice, counterclockwise from the left side (+x).
  func net(spine: (from: Float, to: Float, height: Float), slices: Int, cap: Int, around: [Float]) -> Mesh {
    let rows = slices + 2 * cap
    let mesh = Mesh.largeGrid(rows: rows, columns: around.count - 1) { row, column in
      let forward: Float
      var start = Point3(0, spine.height, 0)
      if row < cap {
        forward = -(1 - Float(row) / Float(cap)) * .pi / 2
        start.z = spine.from
      } else if row > cap + slices {
        forward = Float(row - cap - slices) / Float(cap) * .pi / 2
        start.z = spine.to
      } else {
        forward = 0
        start.z = spine.from + (spine.to - spine.from) * Float(row - cap) / Float(slices)
      }
      let angle = around[column]
      let direction = Point3(cos(forward) * cos(angle), cos(forward) * sin(angle), sin(forward))
      let point = surface(from: start, toward: direction)
      return (point, normal(at: point))
    }
    return mesh.withoutEmptyTriangles.flipped
  }
}

extension Mesh {
  /// Splits triangles until their sides are short, only where `area` says so. New corners land on the solid.
  /// Whether a side is split depends on that side alone, so neighbours always agree and no cracks appear.
  func refined(on solid: Solid, to longest: Float, in area: (Point3) -> Bool) -> Mesh {
    var mesh = self
    for _ in 0..<4 {
      var middles: [UInt64: UInt32] = [:]
      func middle(_ a: UInt32, _ b: UInt32) -> UInt32? {
        let key = UInt64(min(a, b)) << 32 | UInt64(max(a, b))
        if let known = middles[key] { return known }
        let (start, end) = (mesh.positions[Int(min(a, b))], mesh.positions[Int(max(a, b))])
        guard distance(start, end) > longest, area(mix(start, end, t: 0.5)) else { return nil }
        var point = mix(start, end, t: 0.5)
        let normal = solid.normal(at: point)
        point -= normal * solid.distance(point)
        let new = mesh.add(point, normal)
        middles[key] = new
        return new
      }
      var split: [UInt32] = []
      let old = mesh.triangles
      for start in stride(from: 0, to: old.count, by: 3) {
        var corners = [old[start], old[start + 1], old[start + 2]]
        var sides = [middle(corners[0], corners[1]), middle(corners[1], corners[2]), middle(corners[2], corners[0])]
        let count = sides.compactMap(\.self).count
        if count == 0 { split += corners; continue }
        if count == 3, let ab = sides[0], let bc = sides[1], let ca = sides[2] {
          split += [corners[0], ab, ca, ab, corners[1], bc, ca, bc, corners[2], ab, bc, ca]
          continue
        }
        // Turn the triangle so its first side is split, and with two split sides also its second.
        while sides[0] == nil || (count == 2 && sides[1] == nil) {
          corners = [corners[1], corners[2], corners[0]]
          sides = [sides[1], sides[2], sides[0]]
        }
        let ab = sides[0]!
        if let bc = sides[1] {
          split += [ab, corners[1], bc, corners[0], ab, bc, corners[0], bc, corners[2]]
        } else {
          split += [corners[0], ab, corners[2], ab, corners[1], corners[2]]
        }
      }
      if middles.isEmpty { break }
      mesh.triangles = split
    }
    return mesh
  }
}
