import simd

/// A line in the side view through `point`, facing `normal` (both as z, y). It bulges towards the middle of the vehicle.
struct Slope: Sendable {
  var point: Point2
  var normal: Point2
  var bulge: Float

  func distance(z: Float, y: Float, x: Float) -> Float { normal.x * (z - point.x) + normal.y * (y - point.y) + bulge * x * x }
}

/// The open load space behind a pickup's cab: its outline seen from above (x, z) and how deep it goes.
struct LoadBed: Sendable {
  var outline: [Point2]
  var floor: Float
}

/// The measurements that tell one car from another. Metres. Outlines seen from the side are (z, y), from the front or
/// behind (distance from the middle, y), and from above (distance from the middle, z).
struct CarShape: Sendable {
  // Running gear
  var frontAxle, rearAxle, wheelRadius, archRadius: Float
  /// How far the wheels stand from the middle, and how wide they are.
  var track, tyreWidth: Float
  var sill: Float
  // The body below the windows
  var halfWidth, waist, waistReach: Float
  var nose, tail: Float
  /// How round the corners are, seen from above.
  var corner: Float
  var deck, deckRise, bonnetDrop: Float
  var bonnetStart, bonnetEnd: Float
  // The cabin
  var screen, back: Slope
  var lean, leanHeight, leanSlope: Float
  var roof, roofPeak, roofCurve: Float
  var cabinBack, cabinFloor: Float
  var spineBack, spineFront, spineHeight: Float
  // Glass
  var sideWindows: [[Point2]]
  var windscreen, rearGlass: [Point2]
  var windscreenFrom, rearGlassTo: Float
  // Lamps and intake
  var headlamp, headlampHalf, taillamp, taillampHalf: Point2
  var intakeHeight: Float
  var intakeHalf: Point2
  var skirt: Float
  // Gaps
  var frontDoor: [Point2]
  var rearDoor: [Point2]
  var bonnetLid: [Point2]
  var bonnetAbove: Float
  var tailDoor: [Point2]? = nil
  var bootLid: [Point2]? = nil
  /// A van's back doors open in the middle.
  var splitTail = false
  var flap: Point2
  // Details
  var mirror: Point2
  var handles: [Float]
  var handleHeight: Float
  var frontPlate, rearPlate: Float
  /// Dark plastic around the wheels.
  var cladding = false
  var roofRails = false
  var bed: LoadBed? = nil
  /// The longest side of a triangle in the curved parts of the glass. Cars with much glass use longer ones.
  var glassDetail: Float = 0.052
  /// The tail lamps are only drawn behind this, so they do not run along the sides.
  var taillampTo: Float = -0.8
  /// Cuts along the body. Long cars with many parts use fewer, to stay within the triangle limit.
  var slices = 44
}

extension VehicleParts {
  static func car(_ shape: CarShape) -> VehicleParts { CarBuilder(shape: shape).build() }
}

private struct CarBuilder {
  let shape: CarShape

  /// Distance to the nearest axle, seen from the side.
  private func reach(_ point: Point3) -> Float {
    min(
      length(Point2(point.z - shape.frontAxle, point.y - shape.wheelRadius)),
      length(Point2(point.z - shape.rearAxle, point.y - shape.wheelRadius)))
  }

  // MARK: The body as one surface

  private var solid: Solid {
    let s = shape
    return Solid { point in
      let (x, y, z) = (abs(point.x), point.y, point.z)
      let reach = min(length(Point2(z - s.frontAxle, y - s.wheelRadius)), length(Point2(z - s.rearAxle, y - s.wheelRadius)))

      // Below the windows: sides that bulge a little and swell over the wheels.
      let flare: Float = 0.030 * (1 - smooth(s.archRadius, s.archRadius + 0.20, reach))
      let height: Float = (y - s.waist) / s.waistReach
      let side: Float = x - (s.halfWidth - 0.050 * height * height - 0.030 * pow(z / 1.9, 2) + flare)
      let nose: Float = z - (s.nose - 0.16 * pow((y - 0.48) / 0.40, 2) * min(1, 0.48 / s.waist + 0.2) - 0.14 * x * x)
      let tail: Float = -z - (s.tail - 0.10 * pow((y - s.waist) / s.waistReach, 2) - 0.10 * x * x)
      // The bonnet drops towards the nose. Behind it, the shoulder line rises slightly to the tail.
      let bonnet = smooth(s.bonnetStart, s.bonnetEnd, z)
      let deck: Float = y - (s.deck - s.deckRise * z - s.bonnetDrop * bonnet - 0.055 * x * x)
      let floor: Float = s.sill - y
      var lower = both(nose, tail, round: 0.1)
      lower = both(lower, side, round: s.corner)
      lower = both(lower, deck, round: 0.17)
      lower = both(lower, floor, round: 0.12)

      // The cabin: leaning glass all around under a gently curved roof.
      let lean: Float = (x - (s.lean - s.leanSlope * (y - s.leanHeight) - 0.035 * pow((z + 0.35) / 1.2, 2))) * 0.965
      let screen = s.screen.distance(z: z, y: y, x: x)
      let back = s.back.distance(z: z, y: y, x: x)
      let roof: Float = y - (s.roof - s.roofCurve * pow(z - s.roofPeak, 2) - 0.085 * x * x)
      var cabin = both(screen, back, round: 0.1)
      cabin = both(cabin, lean, round: 0.22)
      cabin = both(cabin, roof, round: 0.20)
      // It ends inside the lower body, so only what is above the shoulder shows.
      cabin = both(cabin, s.cabinBack - z, round: 0.12)
      cabin = both(cabin, s.cabinFloor - y, round: 0.05)

      return either(lower, cabin, round: 0.085)
    }
  }

  /// More points where the shape bends and fewer underneath, where nobody looks.
  private var around: [Float] {
    let low = max(atan2(shape.spineHeight - shape.sill, shape.halfWidth), 0.14 * .pi)
    let bottom = (0..<8).map { -Float.pi + low + Float($0) / 8 * (.pi - 2 * low) }
    let rest = (0...86).map { -low + Float($0) / 86 * (.pi + 2 * low) }
    return bottom + rest
  }

  /// A point on the side of the body, for mirrors and handles.
  private func side(_ z: Float, _ y: Float) -> Point3 { solid.surface(from: Point3(0, y, z), toward: [1, 0, 0]) }

  // MARK: Lines drawn on it

  private func fromSide(_ outline: @escaping @Sendable (Point2) -> Float) -> (Point3) -> Float {
    { max(outline(Point2($0.z, $0.y)), 0.50 - abs($0.x)) }
  }

  private func fromFront(from z: Float = 0.25, _ outline: @escaping @Sendable (Point2) -> Float) -> (Point3) -> Float {
    { max(outline(Point2(abs($0.x), $0.y)), z - $0.z) }
  }

  private func fromBehind(to z: Float = -0.8, _ outline: @escaping @Sendable (Point2) -> Float) -> (Point3) -> Float {
    { max(outline(Point2(abs($0.x), $0.y)), $0.z - z) }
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
    let (archRadius, wheelRadius, sill) = (shape.archRadius, shape.wheelRadius, shape.sill)
    let inner = shape.track - 0.29
    var skin = solid.net(
      spine: (from: shape.spineBack, to: shape.spineFront, height: shape.spineHeight), slices: shape.slices, cap: 19, around: around)

    // Wheel arches: a rounded edge in the paint, then a dark well.
    let arches = skin.cut { max(reach($0) - archRadius, inner - abs($0.x)) }
    skin = arches.outside
    let edges = arches.rim.filter { abs($0.from.x) > inner + 0.01 || abs($0.to.x) > inner + 0.01 }
    func inward(_ depth: Float) -> (Point3, Point3) -> Point3 {
      { point, _ in Point3(max(abs(point.x) - depth, inner - 0.01) * (point.x < 0 ? -1 : 1), point.y, point.z) }
    }
    parts.add(Mesh.band(edges, to: inward(0.035)), .paint, to: .body)
    parts.add(Mesh.band(edges, to: inward(0.6)).raised(by: -0.004), .gap, to: .body)
    for z in [shape.frontAxle, shape.rearAxle] {
      let wall = Mesh.turned([Point2(inner - 0.005, archRadius + 0.02), Point2(inner - 0.004, 0.0005)], segments: 40).facingOut(along: [1, 0, 0])
        .moved(by: [0, wheelRadius, z]).cut { sill + 0.02 - $0.y }.inside
      parts.add(wall + wall.mirrored, .gap, to: .body)
    }

    if shape.cladding {
      let ring = skin.cut { max(reach($0) - archRadius - 0.075, inner - abs($0.x)) }
      skin = ring.outside
      parts.add(ring.inside.raised(by: 0.004), .trim, to: .body)
    }

    // Glass, a little deeper than the paint, in a dark frame.
    var windows = shape.sideWindows.map { fromSide(Outline.polygon($0, round: 0.045)) }
    windows.append(fromFront(from: shape.windscreenFrom, Outline.polygon(shape.windscreen, round: 0.06)))
    windows.append(fromBehind(to: shape.rearGlassTo, Outline.polygon(shape.rearGlass, round: 0.06)))
    for window in windows {
      let frame = skin.cut { window($0) - 0.012 }
      skin = frame.outside
      let pane = frame.inside.cut(window)
      parts.add(Mesh.band(frame.rim) { $0 - $1 * 0.010 }, .trim, to: .body)
      parts.add(pane.outside.raised(by: -0.006), .trim, to: .body)
      // Glass shows every bend in its reflections, so its triangles are smaller towards the sides, where it curves.
      var glass = pane.inside.refined(on: solid, to: shape.glassDetail) { abs($0.x) > 0.36 }
      glass.normals = glass.positions.map { solid.normal(at: $0, within: 0.05) }
      parts.add(glass.raised(by: -0.006), .glass, to: .glass)
    }

    // Lamps, let into the corners. Their small curves need smaller triangles.
    let headlamp = fromFront(Outline.pill(shape.headlamp, shape.headlampHalf, round: shape.headlampHalf.min()))
    let taillamp = fromBehind(to: shape.taillampTo, Outline.pill(shape.taillamp, shape.taillampHalf, round: min(shape.taillampHalf.min(), 0.06)))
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
        let eye = Outline.pill(shape.headlamp, Point2(shape.headlampHalf.x * 0.45, 0.011), round: 0.011)
        let beam = ring.inside.refined(on: solid, to: 0.024) { _ in true }.cut(fromFront(eye))
        parts.add(beam.inside.raised(by: -0.008), .headlight, to: part)
        parts.add(beam.outside.raised(by: -0.012), .lampGlass, to: part)
      } else {
        parts.add(lens.inside.raised(by: -0.008), .taillight, to: part)
      }
    }

    // Dark lower edge, air intake and rear bumper insert.
    let intake = fromFront(Outline.pill(Point2(0, shape.intakeHeight), shape.intakeHalf, round: min(shape.intakeHalf.min(), 0.05)))
    skin = skin.refined(on: solid, to: 0.06) { abs(intake($0)) < 0.06 }.refined(on: solid, to: 0.034) { abs(intake($0)) < 0.022 }
    let opening = skin.cut(intake)
    skin = opening.outside
    parts.add(Mesh.band(opening.rim) { $0 - $1 * 0.03 }, .trim, to: .body)
    parts.add(opening.inside.raised(by: -0.03), .gap, to: .body)
    let skirt = skin.cut { $0.y - shape.skirt }
    skin = skirt.outside
    parts.add(skirt.inside, .trim, to: .body)

    // The gaps around doors, bonnet, tailgate and fuel flap.
    let archGap = archRadius + (shape.cladding ? 0.09 : 0.055)
    let frontDoor = Outline.polygon(shape.frontDoor, round: 0.06)
    let rearDoor = Outline.polygon(shape.rearDoor, round: 0.06)
    let bonnet = Outline.polygon(shape.bonnetLid, round: 0.09)
    let flap = Outline.pill(shape.flap, Point2(0.066, 0.066), round: 0.03)
    skin = skin.refined(on: solid, to: 0.022) { $0.x > 0.5 && abs(flap(Point2($0.z, $0.y))) < 0.02 }
    let bonnetAbove = shape.bonnetAbove
    var seams: [(Point3) -> Float] = [
      { [reach] point in max(frontDoor(Point2(point.z, point.y)), 0.50 - abs(point.x), archGap - reach(point)) },
      { [reach] point in max(rearDoor(Point2(point.z, point.y)), 0.50 - abs(point.x), archGap - reach(point)) },
      { point in max(bonnet(Point2(abs(point.x), point.z)), bonnetAbove - point.y) },
      { point in max(flap(Point2(point.z, point.y)), 0.5 - point.x) },
    ]
    if let tail = shape.tailDoor { seams.append(fromBehind(Outline.polygon(tail, round: 0.05))) }
    if let boot = shape.bootLid {
      let lid = Outline.polygon(boot, round: 0.07)
      seams.append { point in max(lid(Point2(abs(point.x), point.z)), 0.85 - point.y) }
    }
    if shape.splitTail, let tail = shape.tailDoor {
      let (low, high) = (tail.map(\.y).min()!, tail.map(\.y).max()!)
      seams.append { point in max(point.x, point.z + 1.6, low - point.y, point.y - high) }
    }
    for seam in seams {
      let line = evenly(seam)
      let outer = skin.cut { line($0) - 0.0035 }
      let inner = outer.inside.cut { line($0) + 0.0035 }
      skin = outer.outside + inner.inside
      parts.add(inner.outside, .gap, to: .body)
    }
    // The load space is let into the top behind the cab, with dark walls and floor.
    if let bed = shape.bed {
      let outline = Outline.polygon(bed.outline, round: 0.07)
      let hole = skin.cut { max(outline(Point2($0.x, $0.z)), bed.floor + 0.04 - $0.y) }
      skin = hole.outside
      parts.add(Mesh.band(hole.rim) { point, _ in Point3(point.x, bed.floor, point.z) }, .trim, to: .body)
      var floor = hole.inside
      floor.positions = floor.positions.map { Point3($0.x, bed.floor, $0.z) }
      floor.normals = floor.normals.map { _ in Point3(0, 1, 0) }
      parts.add(floor, .trim, to: .body)
    }
    parts.add(skin, .paint, to: .body)

    addDetails(to: &parts)
    addPlates(to: &parts)

    let left = VehicleParts.Wheel.fiveSpoke(axle: [shape.track, wheelRadius, shape.frontAxle], radius: wheelRadius, width: shape.tyreWidth)
    var rearLeft = left
    rearLeft.axle.z = shape.rearAxle
    parts.wheels = [.frontLeftWheel: left, .frontRightWheel: left.mirrored(), .rearLeftWheel: rearLeft, .rearRightWheel: rearLeft.mirrored()]
    return parts
  }

  private func addDetails(to parts: inout VehicleParts) {
    // What is under the car, so no light shows between the wheels.
    let under = Point3(shape.track - 0.19, 0.09, min(shape.nose, shape.tail) - 0.365)
    parts.add(Mesh.block(half: under, round: 0.08).moved(by: [0, shape.sill + 0.02, 0]), .gap, to: .body)

    // Mirrors on a short foot.
    let base = side(shape.mirror.x, shape.mirror.y)
    let foot = Mesh.ball(base + Point3(0.02, 0.005, 0), [0.075, 0.020, 0.032], rows: 8, columns: 14)
    let shell = Mesh.ball(base + Point3(0.115, 0.055, 0.005), [0.092, 0.062, 0.052], rows: 16, columns: 26)
    let glass = shell.cut { $0.z - (base.z - 0.022) }
    parts.add(foot + foot.mirrored, .trim, to: .body)
    parts.add(glass.outside + glass.outside.mirrored, .paint, to: .body)
    let pane = glass.inside.raised(by: -0.003)
    parts.add(pane + pane.mirrored, .trim, to: .body)

    for z in shape.handles {
      let place = side(z, shape.handleHeight)
      let handle = Mesh.ball(place + Point3(0.006, 0, 0), [0.014, 0.0125, 0.075], rows: 8, columns: 12)
      parts.add(handle + handle.mirrored, .paint, to: .body)
    }

    if shape.roofRails {
      let solid = solid
      let (from, to) = (shape.back.point.x + 0.55, shape.screen.point.x - 0.85)
      let points = (0...8).map { step in
        let z = from + (to - from) * Float(step) / 8
        let top = solid.surface(from: Point3(0.56, shape.cabinFloor + 0.1, z), toward: [0, 1, 0])
        return top + Point3(0, 0.045, 0)
      }
      let feet = [points[0], points[8]].map { Mesh.tube([$0, $0 - Point3(0, 0.06, 0)], radius: 0.018, segments: 8) }
      let rail = Mesh.tube(points, radius: 0.018, segments: 8) + feet[0] + feet[1]
      parts.add(rail + rail.mirrored, .trim, to: .body)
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
    parts.plates = [.frontPlate: mount(shape.frontPlate, 1), .rearPlate: mount(shape.rearPlate, -1)]
    for plate in parts.plates.values {
      // A dark holder, so the plate is not a sticker.
      let holder = Mesh.block(half: Point3(half.x + 0.012, half.y + 0.012, 0.020), round: 0.012)
      let turn = simd_quatf(simd_float3x3(plate.right, plate.up, plate.facing))
      parts.add(holder.turned(turn).moved(by: plate.center - plate.facing * 0.022), .trim, to: .body)
    }
  }
}

