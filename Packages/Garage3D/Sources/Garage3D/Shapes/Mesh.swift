import Dispatch
import simd

typealias Point3 = SIMD3<Float>
typealias Point2 = SIMD2<Float>

/// Triangles with smooth normals. Seen from outside, corners run counterclockwise.
struct Mesh: Sendable {
  var positions: [Point3] = []
  var normals: [Point3] = []
  /// Only plates have a picture on them.
  var uvs: [Point2] = []
  var triangles: [UInt32] = []

  var triangleCount: Int { triangles.count / 3 }

  mutating func add(_ position: Point3, _ normal: Point3) -> UInt32 {
    positions.append(position)
    normals.append(normal)
    return UInt32(positions.count - 1)
  }

  mutating func append(_ other: Mesh) {
    let start = UInt32(positions.count)
    positions += other.positions
    normals += other.normals
    uvs += other.uvs
    triangles += other.triangles.map { $0 + start }
  }

  static func + (left: Mesh, right: Mesh) -> Mesh {
    var sum = left
    sum.append(right)
    return sum
  }

  func moved(by offset: Point3) -> Mesh {
    var copy = self
    copy.positions = positions.map { $0 + offset }
    return copy
  }

  func turned(_ rotation: simd_quatf) -> Mesh {
    var copy = self
    copy.positions = positions.map(rotation.act)
    copy.normals = normals.map(rotation.act)
    return copy
  }

  /// The same shape on the other side of the vehicle.
  var mirrored: Mesh {
    var copy = self
    let flip = Point3(-1, 1, 1)
    copy.positions = positions.map { $0 * flip }
    copy.normals = normals.map { $0 * flip }
    return copy.flipped
  }

  /// The same surface seen from its other side, for grids that run the other way.
  var flipped: Mesh {
    var copy = self
    copy.triangles = stride(from: 0, to: triangles.count, by: 3).flatMap { [triangles[$0], triangles[$0 + 2], triangles[$0 + 1]] }
    return copy
  }

  /// Presses the surface in, or lifts it, along its own normals.
  func raised(by height: Float) -> Mesh {
    var copy = self
    copy.positions = zip(positions, normals).map { $0 + $1 * height }
    return copy
  }

  // MARK: Cutting

  /// A piece of a cut edge. The part that was cut out lies on its left, seen from outside.
  struct Edge: Sendable {
    var from, to: Point3
    var fromNormal, toNormal: Point3
  }

  struct Cut {
    var inside = Mesh()
    var outside = Mesh()
    var rim: [Edge] = []
  }

  /// Splits the surface exactly along the line where `shape` is zero, so windows and gaps get smooth edges whatever the triangles are.
  /// - Parameter shape: Below zero inside.
  func cut(_ shape: (Point3) -> Float) -> Cut {
    let values = positions.map(shape)
    var cut = Cut()
    var insideIndex: [UInt32: UInt32] = [:]
    var outsideIndex: [UInt32: UInt32] = [:]
    var crossings: [UInt64: (inside: UInt32, outside: UInt32)] = [:]

    func corner(_ index: UInt32, _ isInside: Bool) -> UInt32 {
      if let known = isInside ? insideIndex[index] : outsideIndex[index] { return known }
      let (position, normal) = (positions[Int(index)], normals[Int(index)])
      let new = isInside ? cut.inside.add(position, normal) : cut.outside.add(position, normal)
      if isInside { insideIndex[index] = new } else { outsideIndex[index] = new }
      return new
    }
    func crossing(_ a: UInt32, _ b: UInt32) -> (inside: UInt32, outside: UInt32) {
      let (low, high) = (min(a, b), max(a, b))
      let key = UInt64(low) << 32 | UInt64(high)
      if let known = crossings[key] { return known }
      let (start, end) = (positions[Int(low)], positions[Int(high)])
      let startsInside = values[Int(low)] < 0
      var (near, far): (Float, Float) = (0, 1)
      for _ in 0..<14 {
        let middle = (near + far) / 2
        if (shape(mix(start, end, t: middle)) < 0) == startsInside { near = middle } else { far = middle }
      }
      let share = (near + far) / 2
      let position = mix(start, end, t: share)
      let normal = normalize(mix(normals[Int(low)], normals[Int(high)], t: share))
      let new = (inside: cut.inside.add(position, normal), outside: cut.outside.add(position, normal))
      crossings[key] = new
      return new
    }

    for start in stride(from: 0, to: triangles.count, by: 3) {
      let corners = [triangles[start], triangles[start + 1], triangles[start + 2]]
      let isInside = corners.map { values[Int($0)] < 0 }
      if isInside.allSatisfy({ $0 }) {
        cut.inside.triangles += corners.map { corner($0, true) }
      } else if !isInside.contains(true) {
        cut.outside.triangles += corners.map { corner($0, false) }
      } else {
        // One corner is alone on its side of the line.
        let lone = isInside.filter { $0 }.count == 1
        let first = isInside.firstIndex(of: lone)!
        let (a, b, c) = (corners[first], corners[(first + 1) % 3], corners[(first + 2) % 3])
        let (ab, ca) = (crossing(a, b), crossing(c, a))
        if lone {
          cut.inside.triangles += [corner(a, true), ab.inside, ca.inside]
          let (b, c) = (corner(b, false), corner(c, false))
          cut.outside.triangles += [ab.outside, b, c, ab.outside, c, ca.outside]
        } else {
          cut.outside.triangles += [corner(a, false), ab.outside, ca.outside]
          let (b, c) = (corner(b, true), corner(c, true))
          cut.inside.triangles += [ab.inside, b, c, ab.inside, c, ca.inside]
        }
        let (from, to) = lone ? (ab.inside, ca.inside) : (ca.inside, ab.inside)
        cut.rim.append(
          Edge(
            from: cut.inside.positions[Int(from)], to: cut.inside.positions[Int(to)], fromNormal: cut.inside.normals[Int(from)],
            toNormal: cut.inside.normals[Int(to)]))
      }
    }
    return cut
  }

  /// A band from a cut edge to where `move` takes each point: the thickness of a door, a wheel arch or a lamp.
  static func band(_ rim: [Edge], to move: (_ position: Point3, _ normal: Point3) -> Point3) -> Mesh {
    var mesh = Mesh()
    var smooth: [SIMD3<Int32>: Point3] = [:]
    func key(_ point: Point3) -> SIMD3<Int32> { SIMD3<Int32>((point * 20_000).rounded(.toNearestOrAwayFromZero)) }
    var faces: [(Edge, Point3, Point3)] = []
    for edge in rim {
      let (from, to) = (move(edge.from, edge.fromNormal), move(edge.to, edge.toNormal))
      let across = cross(edge.to - edge.from, from - edge.from)
      guard length_squared(across) > 1e-14 else { continue }
      let normal = normalize(across)
      smooth[key(edge.from), default: .zero] += normal
      smooth[key(edge.to), default: .zero] += normal
      faces.append((edge, from, to))
    }
    for (edge, from, to) in faces {
      let (start, end) = (normalize(smooth[key(edge.from)]!), normalize(smooth[key(edge.to)]!))
      let corners = [mesh.add(edge.from, start), mesh.add(edge.to, end), mesh.add(to, end), mesh.add(from, start)]
      mesh.triangles += [corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]]
    }
    return mesh
  }

  // MARK: Simple shapes

  /// A grid of points, such as a ball or a turned profile. `rows` run along the first index.
  static func grid(rows: Int, columns: Int, _ vertex: (_ row: Int, _ column: Int) -> (position: Point3, normal: Point3)) -> Mesh {
    var mesh = Mesh()
    for row in 0...rows {
      for column in 0...columns {
        let point = vertex(row, column)
        _ = mesh.add(point.position, point.normal)
      }
    }
    mesh.connect(rows: rows, columns: columns)
    return mesh
  }

  /// The same, worked out on every core. For surfaces that take a while.
  static func largeGrid(
    rows: Int, columns: Int, _ vertex: @Sendable (_ row: Int, _ column: Int) -> (position: Point3, normal: Point3)
  ) -> Mesh {
    let width = columns + 1
    var points = [(position: Point3, normal: Point3)](repeating: (.zero, .zero), count: (rows + 1) * width)
    points.withUnsafeMutableBufferPointer { buffer in
      // Each row writes only its own part.
      nonisolated(unsafe) let base = buffer.baseAddress!
      DispatchQueue.concurrentPerform(iterations: rows + 1) { row in
        for column in 0..<width { base[row * width + column] = vertex(row, column) }
      }
    }
    var mesh = Mesh()
    mesh.positions = points.map(\.position)
    mesh.normals = points.map(\.normal)
    mesh.connect(rows: rows, columns: columns)
    return mesh
  }

  private mutating func connect(rows: Int, columns: Int) {
    let width = UInt32(columns + 1)
    for row in 0..<UInt32(rows) {
      for column in 0..<UInt32(columns) {
        let corner = row * width + column
        triangles += [corner, corner + width, corner + width + 1, corner, corner + width + 1, corner + 1]
      }
    }
  }

  /// Turns a line around the x axis. The line lists x and distance from the axis, and its outside is on the left.
  static func turned(_ line: [Point2], segments: Int, sharpness: Float = 0.8) -> Mesh {
    var mesh = Mesh()
    // A bend sharper than this keeps its edge, so its two sides do not share a normal.
    func side(_ index: Int) -> Point2 {
      let along = normalize(line[index + 1] - line[index])
      return Point2(-along.y, along.x)
    }
    for index in 0..<(line.count - 1) {
      let own = side(index)
      func blended(_ other: Int) -> Point2 {
        guard line.indices.contains(other), other < line.count - 1 else { return own }
        let next = side(other)
        return dot(own, next) > sharpness ? normalize(own + next) : own
      }
      let normals = [blended(index - 1), blended(index + 1)]
      mesh.append(
        grid(rows: 1, columns: segments) { row, column in
          let angle = Float(column) / Float(segments) * 2 * .pi
          let (point, normal) = (line[index + row], normals[row])
          return (
            Point3(point.x, point.y * cos(angle), point.y * sin(angle)), Point3(normal.x, normal.y * cos(angle), normal.y * sin(angle))
          )
        })
    }
    return mesh.flipped
  }

  static func ball(_ center: Point3, _ radius: Point3, rows: Int = 14, columns: Int = 24) -> Mesh {
    grid(rows: rows, columns: columns) { row, column in
      let (down, around) = (Float(row) / Float(rows) * .pi, Float(column) / Float(columns) * 2 * .pi)
      let direction = Point3(sin(down) * sin(around), cos(down), sin(down) * cos(around))
      return (center + direction * radius, normalize(direction / radius))
    }
  }
}

extension Mesh {
  /// Turns triangles and normals around where they do not point along `direction`. For shapes that all face one way.
  func facingOut(along direction: Point3) -> Mesh {
    var copy = self
    copy.normals = normals.map { dot($0, direction) < 0 ? -$0 : $0 }
    for start in stride(from: 0, to: triangles.count, by: 3) {
      let corners = triangles[start...start + 2].map { positions[Int($0)] }
      if dot(cross(corners[1] - corners[0], corners[2] - corners[0]), direction) < 0 { copy.triangles.swapAt(start + 1, start + 2) }
    }
    return copy
  }

  var reversedNormals: Mesh {
    var copy = self
    copy.normals = normals.map { -$0 }
    return copy
  }

  /// The ends of a net meet in one point, which leaves triangles without a surface.
  var withoutEmptyTriangles: Mesh {
    var copy = self
    copy.triangles = []
    copy.triangles.reserveCapacity(triangles.count)
    for start in stride(from: 0, to: triangles.count, by: 3) {
      let (a, b, c) = (positions[Int(triangles[start])], positions[Int(triangles[start + 1])], positions[Int(triangles[start + 2])])
      if length_squared(cross(b - a, c - a)) > 1e-14 { copy.triangles += triangles[start...start + 2] }
    }
    return copy
  }
}
