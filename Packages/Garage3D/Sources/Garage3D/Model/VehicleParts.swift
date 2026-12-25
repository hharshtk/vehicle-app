import VehicleCore
import simd

/// The part names every model uses, whether it is built here or comes from a USDZ file. See "Asset contract" in the brief.
public enum PartName: String, CaseIterable, Sendable {
  case body = "Body"
  case glass = "Glass"
  case headlights = "Headlights"
  case taillights = "Taillights"
  case frontPlate = "FrontPlate"
  case rearPlate = "RearPlate"
  case frontLeftWheel = "Wheel_FL"
  case frontRightWheel = "Wheel_FR"
  case rearLeftWheel = "Wheel_RL"
  case rearRightWheel = "Wheel_RR"
  case frontWheel = "Wheel_F"
  case rearWheel = "Wheel_R"

  var isWheel: Bool { rawValue.hasPrefix("Wheel_") }

  /// What a model of this body type must contain.
  public static func required(for type: BodyType) -> [PartName] {
    type.isTwoWheeler
      ? [.body, .headlights, .taillights, .rearPlate, .frontWheel, .rearWheel]
      : [
        .body, .glass, .headlights, .taillights, .frontPlate, .rearPlate, .frontLeftWheel, .frontRightWheel, .rearLeftWheel, .rearRightWheel,
      ]
  }
}

/// What a surface is made of.
enum Finish: String, CaseIterable, Sendable {
  case paint, glass, trim, gap, rubber, rim, hub, headlight, lampGlass, taillight, plate
}

/// Where a plate hangs: its middle, its size and the way it faces.
struct PlateMount: Sendable, Equatable {
  var center: Point3
  /// Half the width and half the height.
  var half: Point2
  /// Straight out of the plate.
  var facing: Point3

  /// To the right on the plate, as someone reading it sees it.
  var right: Point3 { normalize(cross([0, 1, 0], facing)) }
  var up: Point3 { cross(facing, right) }

  var corners: [Point3] {
    [Point2(-1, -1), Point2(1, -1), Point2(1, 1), Point2(-1, 1)].map { center + right * ($0.x * half.x) + up * ($0.y * half.y) }
  }
}

/// A vehicle as plain geometry, before RealityKit sees it. Metres, y up, facing +z, standing on the ground around the origin.
struct VehicleParts: Sendable {
  struct Wheel: Sendable {
    var axle: Point3
    var radius: Float
    var surfaces: [Finish: Mesh]
  }

  /// Surfaces of each part that does not move on its own. Everything that is not in the contract, such as bumpers, belongs to the body.
  var surfaces: [PartName: [Finish: Mesh]] = [:]
  var wheels: [PartName: Wheel] = [:]
  var plates: [PartName: PlateMount] = [:]

  var triangleCount: Int {
    let fixed = surfaces.values.flatMap(\.values) + wheels.values.flatMap(\.surfaces.values)
    return fixed.reduce(0) { $0 + $1.triangleCount }
  }

  static func make(_ type: BodyType) -> VehicleParts {
    switch type {
    case .hatchback: car(.hatchback)
    case .sedan: car(.sedan)
    case .suv: car(.suv)
    case .pickup: car(.pickup)
    case .van: car(.van)
    case .motorcycle: motorcycle()
    case .scooter: scooter()
    }
  }

  mutating func add(_ mesh: Mesh, _ finish: Finish, to part: PartName) {
    surfaces[part, default: [:]][finish, default: Mesh()].append(mesh)
  }
}
