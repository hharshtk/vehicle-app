import simd

extension VehicleParts {
  /// A small, friendly five-door hatchback. An original shape, not a real model.
  static func hatchback() -> VehicleParts { HatchbackBuilder().build() }
}

private struct HatchbackBuilder {
  let frontAxle: Float = 1.24
  let rearAxle: Float = -1.21
  let wheelRadius: Float = 0.345
  let archRadius: Float = 0.398
  let sill: Float = 0.205

  /// Distance to the nearest axle, seen from the side.
  private func reach(_ point: Point3) -> Float {
    min(length(Point2(point.z - frontAxle, point.y - wheelRadius)), length(Point2(point.z - rearAxle, point.y - wheelRadius)))
  }

  // MARK: The body as one surface

  private var solid: Solid {
    Solid { point in
      let (x, y, z) = (abs(point.x), point.y, point.z)

      // Below the windows: sides that bulge a little and swell over the wheels.
      let flare = 0.030 * (1 - smooth(archRadius, archRadius + 0.20, reach(point)))
      let height = (y - 0.60) / 0.42
      let side = x - (0.862 - 0.050 * height * height - 0.030 * pow(z / 1.9, 2) + flare)
      let nose = z - (1.955 - 0.16 * pow((y - 0.48) / 0.40, 2) - 0.14 * x * x)
      let tail = -z - (1.865 - 0.10 * pow((y - 0.60) / 0.40, 2) - 0.10 * x * x)
      // The bonnet drops towards the nose. Behind it, the shoulder line rises slightly to the tail.
      let bonnet = smooth(0.70, 2.05, z)
      let deck = y - (0.985 - 0.018 * z - 0.17 * bonnet - 0.055 * x * x)
      let floor = sill - y
      var lower = both(nose, tail, round: 0.1)
      lower = both(lower, side, round: 0.50)
      lower = both(lower, deck, round: 0.17)
      lower = both(lower, floor, round: 0.12)

      // The cabin: leaning glass all around under a gently curved roof.
      let lean = (x - (0.775 - 0.27 * (y - 0.95) - 0.035 * pow((z + 0.35) / 1.2, 2))) * 0.965
      let screen = 0.585 * (z - 1.05) + 0.811 * (y - 0.93) + 0.13 * x * x
      let hatch = -0.790 * (z + 1.70) + 0.613 * (y - 0.95) + 0.10 * x * x
      let roof = y - (1.505 - 0.050 * pow(z + 0.30, 2) - 0.085 * x * x)
      var cabin = both(screen, hatch, round: 0.1)
      cabin = both(cabin, lean, round: 0.22)
      cabin = both(cabin, roof, round: 0.20)
      // It ends inside the lower body, so only what is above the shoulder shows.
      cabin = both(cabin, -z - 1.69, round: 0.12)
      cabin = both(cabin, 0.78 - y, round: 0.05)

      return either(lower, cabin, round: 0.085)
    }
  }

  /// More points where the shape bends and fewer underneath, where nobody looks.
  private var around: [Float] {
    let bottom = (0..<8).map { -Float.pi * 0.86 + Float($0) / 8 * .pi * 0.72 }
    let rest = (0...86).map { -Float.pi * 0.14 + Float($0) / 86 * .pi * 1.28 }
    return bottom + rest
  }

  /// A point on the side of the body, for mirrors and handles.
  private func side(_ z: Float, _ y: Float) -> Point3 { solid.surface(from: Point3(0, y, z), toward: [1, 0, 0]) }

  // MARK: Lines drawn on it

  private func fromSide(_ outline: @escaping @Sendable (Point2) -> Float) -> (Point3) -> Float {
    { max(outline(Point2($0.z, $0.y)), 0.50 - abs($0.x)) }
  }

  private func fromFront(_ outline: @escaping @Sendable (Point2) -> Float) -> (Point3) -> Float {
    { max(outline(Point2(abs($0.x), $0.y)), 0.25 - $0.z) }
  }

  private func fromBehind(_ outline: @escaping @Sendable (Point2) -> Float) -> (Point3) -> Float {
    { max(outline(Point2(abs($0.x), $0.y)), $0.z + 0.8) }
  }

  /// Distances along the surface. Where the surface turns away from a drawing, a line would otherwise get wider.
  private func evenly(_ shape: @escaping (Point3) -> Float) -> (Point3) -> Float {
    { [solid] point in
      let distance = shape(point)
      guard abs(distance) < 0.03 else { return distance }
      let step: Float = 0.001
      func slope(_ axis: Point3) -> Float { (shape(point + axis * step) - shape(point - axis * step)) / (2 * step) }
      let slopes = Point3(slope([1, 0, 0]), slope([0, 1, 0]), slope([0, 0, 1]))
      let normal = solid.normal(at: point)
      return distance / max(length(slopes - normal * dot(slopes, normal)), 0.2)
    }
  }

  func build() -> VehicleParts {
    var parts = VehicleParts()
    let solid = solid
    var skin = solid.net(spine: (from: -1.12, to: 1.15, height: 0.62), slices: 44, cap: 19, around: around)

    // Wheel arches: a rounded edge in the paint, then a dark well.
    let arches = skin.cut { max(reach($0) - archRadius, 0.46 - abs($0.x)) }
    skin = arches.outside
    let edges = arches.rim.filter { abs($0.from.x) > 0.47 || abs($0.to.x) > 0.47 }
    func inward(_ depth: Float) -> (Point3, Point3) -> Point3 {
      { point, _ in Point3(max(abs(point.x) - depth, 0.45) * (point.x < 0 ? -1 : 1), point.y, point.z) }
    }
    parts.add(Mesh.band(edges, to: inward(0.035)), .paint, to: .body)
    parts.add(Mesh.band(edges, to: inward(0.6)).raised(by: -0.004), .gap, to: .body)
    for z in [frontAxle, rearAxle] {
      let wall = Mesh.turned([Point2(0.455, archRadius + 0.02), Point2(0.456, 0.0005)], segments: 40).facingOut(along: [1, 0, 0])
        .moved(by: [0, wheelRadius, z]).cut { sill + 0.02 - $0.y }.inside
      parts.add(wall + wall.mirrored, .gap, to: .body)
    }

    // Glass, a little deeper than the paint, in a dark frame.
    let front = Outline.polygon([Point2(0.76, 0.990), Point2(0.27, 1.362), Point2(-0.235, 1.398), Point2(-0.235, 0.990)], round: 0.045)
    let rear = Outline.polygon([Point2(-0.315, 0.990), Point2(-0.315, 1.400), Point2(-1.03, 1.360), Point2(-1.29, 1.07), Point2(-1.23, 0.990)], round: 0.045)
    let windscreen = Outline.polygon([Point2(-0.9, 0.975), Point2(0.625, 0.985), Point2(0.495, 1.400), Point2(-0.9, 1.420)], round: 0.06)
    let backlight = Outline.polygon([Point2(-0.9, 1.035), Point2(0.595, 1.035), Point2(0.49, 1.355), Point2(-0.9, 1.372)], round: 0.06)
    for window in [fromSide(front), fromSide(rear), fromFront(windscreen), fromBehind(backlight)] {
      let frame = skin.cut { window($0) - 0.012 }
      skin = frame.outside
      let pane = frame.inside.cut(window)
      parts.add(Mesh.band(frame.rim) { $0 - $1 * 0.010 }, .trim, to: .body)
      parts.add(pane.outside.raised(by: -0.006), .trim, to: .body)
      // Glass shows every bend in its reflections, so its triangles are smaller towards the sides, where it curves.
      var glass = pane.inside.refined(on: solid, to: 0.052) { abs($0.x) > 0.36 }
      glass.normals = glass.positions.map { solid.normal(at: $0, within: 0.05) }
      parts.add(glass.raised(by: -0.006), .glass, to: .glass)
    }

    // Lamps, let into the corners. Their small curves need smaller triangles.
    let headlamp = fromFront(Outline.pill(Point2(0.61, 0.690), Point2(0.165, 0.078), round: 0.078))
    let taillamp = fromBehind(Outline.pill(Point2(0.665, 0.800), Point2(0.085, 0.105), round: 0.06))
    for (lamp, part) in [(headlamp, PartName.headlights), (taillamp, .taillights)] {
      skin = skin.refined(on: solid, to: 0.024) { abs(lamp($0)) < 0.03 }
      let bezel = skin.cut(lamp)
      skin = bezel.outside
      parts.add(Mesh.band(bezel.rim) { $0 - $1 * 0.016 }, .trim, to: .body)
      let lens = bezel.inside.cut { lamp($0) + 0.017 }
      parts.add(lens.outside.raised(by: -0.014), .trim, to: .body)
      if part == .headlights {
        // A bright ring around a clear lens.
        let ring = lens.inside.cut { lamp($0) + 0.032 }
        parts.add(ring.outside.raised(by: -0.008), .headlight, to: part)
        let eye = Outline.pill(Point2(0.61, 0.690), Point2(0.075, 0.011), round: 0.011)
        let beam = ring.inside.refined(on: solid, to: 0.024) { _ in true }.cut(fromFront(eye))
        parts.add(beam.inside.raised(by: -0.008), .headlight, to: part)
        parts.add(beam.outside.raised(by: -0.012), .lampGlass, to: part)
      } else {
        parts.add(lens.inside.raised(by: -0.008), .taillight, to: part)
      }
    }

    // Dark lower edge, air intake and rear bumper insert.
    let intake = fromFront(Outline.pill(Point2(0, 0.335), Point2(0.50, 0.052), round: 0.05))
    skin = skin.refined(on: solid, to: 0.06) { abs(intake($0)) < 0.06 }.refined(on: solid, to: 0.034) { abs(intake($0)) < 0.022 }
    let opening = skin.cut(intake)
    skin = opening.outside
    parts.add(Mesh.band(opening.rim) { $0 - $1 * 0.03 }, .trim, to: .body)
    parts.add(opening.inside.raised(by: -0.03), .gap, to: .body)
    let skirt = skin.cut { $0.y - 0.262 }
    skin = skirt.outside
    parts.add(skirt.inside, .trim, to: .body)

    // The gaps around doors, bonnet, tailgate and fuel flap.
    let archGap = archRadius + 0.055
    let frontDoor = Outline.polygon([Point2(0.80, 0.34), Point2(0.80, 1.00), Point2(0.285, 1.392), Point2(-0.275, 1.430), Point2(-0.275, 0.34)], round: 0.06)
    let rearDoor = Outline.polygon([Point2(-0.275, 0.34), Point2(-0.275, 1.430), Point2(-1.05, 1.392), Point2(-1.335, 1.06), Point2(-1.20, 0.34)], round: 0.06)
    let bonnet = Outline.polygon([Point2(-0.9, 1.10), Point2(0.655, 1.10), Point2(0.585, 1.69), Point2(-0.9, 1.80)], round: 0.09)
    let tailgate = Outline.polygon([Point2(-0.9, 0.545), Point2(0.545, 0.545), Point2(0.545, 0.99), Point2(0.640, 1.02), Point2(0.535, 1.405), Point2(-0.9, 1.42)], round: 0.05)
    let flap = Outline.pill(Point2(-1.44, 0.845), Point2(0.066, 0.066), round: 0.03)
    skin = skin.refined(on: solid, to: 0.022) { $0.x > 0.5 && abs(flap(Point2($0.z, $0.y))) < 0.02 }
    let seams: [(Point3) -> Float] = [
      fromSide(frontDoor),
      { [reach] point in max(rearDoor(Point2(point.z, point.y)), 0.50 - abs(point.x), archGap - reach(point)) },
      { point in max(bonnet(Point2(abs(point.x), point.z)), 0.72 - point.y) },
      fromBehind(tailgate),
      { point in max(flap(Point2(point.z, point.y)), 0.5 - point.x) },
    ]
    for seam in seams {
      let line = evenly(seam)
      let outer = skin.cut { line($0) - 0.0035 }
      let inner = outer.inside.cut { line($0) + 0.0035 }
      skin = outer.outside + inner.inside
      parts.add(inner.outside, .gap, to: .body)
    }
    parts.add(skin, .paint, to: .body)

    addDetails(to: &parts)
    addPlates(to: &parts)

    let left = VehicleParts.Wheel.fiveSpoke(axle: [0.752, wheelRadius, frontAxle], radius: wheelRadius, width: 0.215)
    var rearLeft = left
    rearLeft.axle.z = rearAxle
    parts.wheels = [.frontLeftWheel: left, .frontRightWheel: left.mirrored(), .rearLeftWheel: rearLeft, .rearRightWheel: rearLeft.mirrored()]
    return parts
  }

  private func addDetails(to parts: inout VehicleParts) {
    // What is under the car, so no light shows between the wheels.
    parts.add(Mesh.block(half: [0.56, 0.09, 1.50], round: 0.08).moved(by: [0, 0.225, 0]), .gap, to: .body)

    // Mirrors on a short foot.
    let base = side(0.70, 0.985)
    let foot = Mesh.ball(base + Point3(0.02, 0.005, 0), [0.075, 0.020, 0.032], rows: 8, columns: 14)
    let shell = Mesh.ball(base + Point3(0.115, 0.055, 0.005), [0.092, 0.062, 0.052], rows: 16, columns: 26)
    let glass = shell.cut { $0.z - (base.z - 0.022) }
    parts.add(foot + foot.mirrored, .trim, to: .body)
    parts.add(glass.outside + glass.outside.mirrored, .paint, to: .body)
    let pane = glass.inside.raised(by: -0.003)
    parts.add(pane + pane.mirrored, .trim, to: .body)

    for z in [Float(-0.135), -1.02] {
      let place = side(z, 0.885)
      let handle = Mesh.ball(place + Point3(0.006, 0, 0), [0.014, 0.0125, 0.075], rows: 8, columns: 12)
      parts.add(handle + handle.mirrored, .paint, to: .body)
    }
  }

  private func addPlates(to parts: inout VehicleParts) {
    let half = Point2(0.262, 0.060)
    func mount(_ height: Float, _ facing: Float) -> PlateMount {
      let start = Point3(0, height, facing)
      let center = solid.surface(from: start, toward: [0, 0, facing])
      let out = solid.normal(at: center)
      return PlateMount(center: center + out * 0.012, half: half, facing: out)
    }
    parts.plates = [.frontPlate: mount(0.475, 1), .rearPlate: mount(0.655, -1)]
    for plate in parts.plates.values {
      // A dark holder, so the plate is not a sticker.
      let holder = Mesh.block(half: Point3(half.x + 0.012, half.y + 0.012, 0.020), round: 0.012)
      let turn = simd_quatf(simd_float3x3(plate.right, plate.up, plate.facing))
      parts.add(holder.turned(turn).moved(by: plate.center - plate.facing * 0.022), .trim, to: .body)
    }
  }
}

extension Mesh {
  /// A flat block with rounded corners and edges, facing +z.
  static func block(half: Point3, round: Float) -> Mesh {
    let solid = Solid { point in
      let beyond = abs(point) - half + round
      return length(max(beyond, Point3.zero)) + min(max(beyond.x, beyond.y, beyond.z), 0) - round
    }
    let steps = 24
    return Mesh.grid(rows: 12, columns: steps) { row, column in
      let (down, turn) = (Float(row) / 12 * .pi, Float(column) / Float(steps) * 2 * .pi)
      let direction = normalize(Point3(sin(down) * sin(turn), cos(down), sin(down) * cos(turn)) * half)
      let point = solid.surface(from: .zero, toward: direction)
      return (point, solid.normal(at: point))
    }.withoutEmptyTriangles
  }
}
