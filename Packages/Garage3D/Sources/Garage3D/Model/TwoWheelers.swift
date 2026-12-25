import simd

/// A motorcycle and a scooter, put together from pieces. Original shapes, not real models.
extension VehicleParts {
  static func motorcycle() -> VehicleParts {
    var parts = VehicleParts()
    let (radius, front, rear): (Float, Float, Float) = (0.32, 0.70, -0.68)
    func body(_ mesh: Mesh, _ finish: Finish) { parts.add(mesh, finish, to: .body) }
    /// The same on both sides.
    func pair(_ mesh: Mesh, _ finish: Finish) { body(mesh + mesh.mirrored, finish) }

    // Tank, seat, tail and side panels.
    body(.panel([(0.42, 0.74), (0.37, 0.90), (0.17, 0.98), (-0.10, 0.88), (-0.14, 0.74), (0.06, 0.66), (0.32, 0.66)], width: 0.165, corner: 0.10, edge: 0.13), .paint)
    body(.panel([(-0.08, 0.83), (-0.60, 0.85), (-0.76, 0.91), (-0.74, 0.82), (-0.45, 0.74), (-0.08, 0.73)], width: 0.115, corner: 0.03, edge: 0.05), .trim)
    body(.panel([(-0.46, 0.79), (-0.72, 0.87), (-0.96, 0.91), (-0.93, 0.80), (-0.62, 0.70)], width: 0.105, corner: 0.03, edge: 0.06), .paint)
    body(.panel([(-0.09, 0.72), (-0.46, 0.76), (-0.40, 0.56), (-0.16, 0.50)], width: 0.130, corner: 0.035, edge: 0.04), .paint)

    // Engine, with its fins and round covers.
    body(.panel([(0.24, 0.62), (0.28, 0.40), (0.12, 0.24), (-0.18, 0.24), (-0.22, 0.46), (-0.08, 0.64)], width: 0.105, corner: 0.05, edge: 0.05), .hub)
    for step in 0..<4 {
      let height = 0.45 + Float(step) * 0.047
      body(Mesh.block(half: [0.13, 0.011, 0.11], round: 0.01).moved(by: [0, height, 0.13]), .trim)
    }
    pair(.tube([[0.09, 0.36, -0.03], [0.128, 0.36, -0.03]], radius: 0.095, segments: 28), .rim)
    pair(.tube([[0.128, 0.36, -0.03], [0.145, 0.36, -0.03]], radius: 0.045, segments: 20), .hub)

    // Frame.
    body(.tube([[0, 0.90, 0.45], [0, 0.66, 0.28], [0, 0.30, 0.22]], radius: 0.026), .trim)
    body(.tube([[0, 0.90, 0.45], [0, 0.76, 0.05], [0, 0.76, -0.55]], radius: 0.028), .trim)
    pair(.tube([[0.07, 0.40, -0.14], [0.08, 0.32, rear]], radius: 0.030), .trim)
    pair(.tube([[0.12, 0.76, -0.50], [0.12, 0.35, -0.66]], radius: 0.022), .rim)
    pair(.tube([[0.10, 0.30, -0.14], [0.22, 0.30, -0.14]], radius: 0.018), .rubber)
    body(.tube([[0.09, 0.28, -0.20], [0.22, 0.02, -0.24]], radius: 0.014), .trim)

    // Exhaust along the right side.
    body(.tube([[-0.07, 0.46, 0.27], [-0.14, 0.27, 0.20], [-0.16, 0.25, -0.22]], radius: 0.028), .rim)
    body(.tube([[-0.16, 0.25, -0.22], [-0.17, 0.34, -0.82]], radius: 0.052, segments: 18), .rim)
    body(.tube([[-0.17, 0.34, -0.82], [-0.172, 0.348, -0.86]], radius: 0.036, segments: 18), .gap)

    // Fork, mudguards and handlebar.
    pair(.tube([[0.092, radius, front], [0.092, 0.93, 0.47]], radius: 0.027), .rim)
    pair(.tube([[0.092, 0.58, 0.595], [0.092, 0.90, 0.481]], radius: 0.038), .trim)
    body(Mesh.block(half: [0.13, 0.028, 0.045], round: 0.025).moved(by: [0, 0.945, 0.465]), .trim)
    body(.mudguard(over: [0, radius, front], radius: radius + 0.035, angles: 40...140, width: 0.078), .paint)
    body(.mudguard(over: [0, radius, rear], radius: radius + 0.050, angles: 55...145, width: 0.098), .paint)
    pair(.tube([[0, 0.98, 0.45], [0.17, 1.045, 0.40], [0.36, 1.055, 0.36]], radius: 0.017), .trim)
    pair(.tube([[0.28, 1.052, 0.376], [0.40, 1.057, 0.355]], radius: 0.026), .rubber)
    pair(.tube([[0.22, 1.05, 0.39], [0.30, 1.18, 0.40]], radius: 0.009), .trim)
    pair(.ball([0.31, 1.20, 0.40], [0.070, 0.045, 0.024]), .trim)
    body(.ball([0, 1.005, 0.49], [0.075, 0.035, 0.050]), .trim)

    // Lamps.
    body(.ball([0, 0.875, 0.575], [0.125, 0.115, 0.115], rows: 22, columns: 36), .paint)
    body(.ball([0, 0.875, 0.665], [0.102, 0.098, 0.036], rows: 18, columns: 32), .trim)
    parts.add(.ball([0, 0.875, 0.688], [0.082, 0.078, 0.030], rows: 18, columns: 32), .headlight, to: .headlights)
    parts.add(.ball([0, 0.855, -0.955], [0.066, 0.030, 0.032]), .taillight, to: .taillights)
    body(.tube([[0, 0.82, -0.92], [0, 0.66, -1.04]], radius: 0.018), .trim)

    parts.addPlate(.frontPlate, at: [0, 0.725, 0.715], facing: [0, 0, 1], width: 0.150)
    parts.addPlate(.rearPlate, at: [0, 0.670, -1.070], facing: [0, 0, -1], width: 0.155)
    parts.wheels = [
      .frontWheel: .spoked(axle: [0, radius, front], radius: radius, width: 0.110),
      .rearWheel: .spoked(axle: [0, radius, rear], radius: radius, width: 0.145),
    ]
    return parts
  }

  static func scooter() -> VehicleParts {
    var parts = VehicleParts()
    let (radius, front, rear): (Float, Float, Float) = (0.235, 0.66, -0.62)
    func body(_ mesh: Mesh, _ finish: Finish) { parts.add(mesh, finish, to: .body) }
    func pair(_ mesh: Mesh, _ finish: Finish) { body(mesh + mesh.mirrored, finish) }

    // Front shield, floor and the round back.
    body(.sweep([(0.22, 0.25, 0.150), (0.37, 0.36, 0.160), (0.45, 0.55, 0.180), (0.47, 0.76, 0.200), (0.40, 0.94, 0.165)], thickness: 0.055), .paint)
    body(.panel([(0.30, 0.29), (-0.20, 0.29), (-0.20, 0.17), (0.20, 0.17)], width: 0.180, corner: 0.035, edge: 0.06), .paint)
    body(Mesh.block(half: [0.150, 0.018, 0.230], round: 0.016).moved(by: [0, 0.300, 0.02]), .trim)
    body(.panel([(-0.12, 0.20), (-0.07, 0.55), (-0.20, 0.70), (-0.78, 0.74), (-0.98, 0.66), (-0.93, 0.53), (-0.62, 0.50), (-0.40, 0.40), (-0.34, 0.20)], width: 0.210, corner: 0.08, edge: 0.14), .paint)
    body(.panel([(-0.12, 0.72), (-0.22, 0.80), (-0.70, 0.81), (-0.86, 0.77), (-0.80, 0.70), (-0.20, 0.69)], width: 0.140, corner: 0.035, edge: 0.06), .trim)
    pair(.tube([[0.13, 0.75, -0.80], [0.09, 0.77, -0.97], [0, 0.77, -0.99]], radius: 0.014), .trim)

    // Engine, rear arm and exhaust.
    pair(.tube([[0.085, 0.33, -0.28], [0.085, radius, rear]], radius: 0.034), .trim)
    body(.tube([[-0.115, 0.25, -0.44], [0.115, 0.25, -0.44]], radius: 0.085, segments: 22), .hub)
    body(.tube([[-0.15, 0.24, -0.40], [-0.17, 0.31, -0.90]], radius: 0.046, segments: 18), .rim)
    body(.tube([[0.08, 0.20, -0.10], [0.17, 0.02, -0.14]], radius: 0.013), .trim)
    body(.mudguard(over: [0, radius, rear], radius: radius + 0.040, angles: 45...140, width: 0.085), .trim)

    // Fork, front mudguard and the column that goes up behind the shield.
    pair(.tube([[0.078, radius, front], [0.064, 0.52, 0.565]], radius: 0.024), .rim)
    body(.tube([[0, 0.52, 0.565], [0, 0.61, 0.470], [0, 0.78, 0.455], [0, 1.02, 0.420]], radius: 0.030), .trim)
    body(.tube([[-0.064, 0.52, 0.565], [0.064, 0.52, 0.565]], radius: 0.024), .trim)
    body(.mudguard(over: [0, radius, front], radius: radius + 0.040, angles: 28...148, width: 0.090), .paint)

    // Head with its lamp, handlebar and mirrors.
    body(.ball([0, 1.035, 0.425], [0.155, 0.085, 0.110], rows: 22, columns: 36), .paint)
    body(.ball([0, 1.035, 0.515], [0.090, 0.056, 0.030], rows: 16, columns: 30), .trim)
    parts.add(.ball([0, 1.035, 0.532], [0.072, 0.042, 0.026], rows: 16, columns: 30), .headlight, to: .headlights)
    pair(.tube([[0.11, 1.04, 0.41], [0.31, 1.055, 0.36]], radius: 0.017), .trim)
    pair(.tube([[0.23, 1.05, 0.38], [0.35, 1.058, 0.35]], radius: 0.027), .rubber)
    pair(.tube([[0.17, 1.06, 0.40], [0.26, 1.21, 0.39]], radius: 0.009), .trim)
    pair(.ball([0.27, 1.23, 0.39], [0.062, 0.042, 0.022]), .trim)
    parts.add(.ball([0, 0.665, -0.985], [0.075, 0.038, 0.028]), .taillight, to: .taillights)

    parts.addPlate(.frontPlate, at: [0, 0.690, 0.550], facing: [0, 0, 1], width: 0.140)
    parts.addPlate(.rearPlate, at: [0, 0.540, -1.005], facing: [0, 0, -1], width: 0.140)
    parts.wheels = [
      .frontWheel: .spoked(axle: [0, radius, front], radius: radius, width: 0.105),
      .rearWheel: .spoked(axle: [0, radius, rear], radius: radius, width: 0.125),
    ]
    return parts
  }

  /// A plate on its dark holder. It keeps the shape of a car's plate, only smaller.
  /// - Parameter width: Half of it.
  private mutating func addPlate(_ name: PartName, at center: Point3, facing: Point3, width: Float) {
    let half = Point2(width, width * 0.060 / 0.262)
    plates[name] = PlateMount(center: center, half: half, facing: facing)
    let holder = Mesh.block(half: Point3(half.x + 0.008, half.y + 0.008, 0.012), round: 0.008)
    add(holder.moved(by: center - facing * 0.014), .trim, to: .body)
  }
}
