import CoreGraphics
import DesignSystem
import Foundation
import RealityKit
import VehicleCore

/// A vehicle made of RealityKit entities, with the part names of the asset contract. Built here or loaded from a USDZ file.
@MainActor
final class VehicleModel {
  let type: BodyType
  let root: Entity
  /// Length, height and width, with x across the vehicle.
  private(set) var size = Point3(1.8, 1.5, 3.9)
  private(set) var plates: [PartName: PlateMount] = [:]
  private var wheels: [(entity: Entity, rest: simd_quatf, radius: Float)] = []
  /// Surfaces that take the owner's colour.
  private var painted: [(entity: Entity, slots: [Int])] = []
  private var headlamps: [(entity: Entity, slots: [Int])] = []

  /// A model of this name in the app replaces the one built in code. Nothing else has to change.
  static func file(for type: BodyType, in bundle: Bundle = .main) -> URL? {
    bundle.url(forResource: "Car_\(type.rawValue)", withExtension: "usdz")
  }

  static func isAvailable(_ type: BodyType) -> Bool { VehicleParts.isAvailable(type) || file(for: type) != nil }

  static func load(_ type: BodyType) async throws -> VehicleModel {
    if let file = file(for: type), let model = try? await VehicleModel(type, contentsOf: file) { return model }
    return try await VehicleModel(building: type)
  }

  // MARK: Built in code

  private init(building type: BodyType) async throws {
    guard let parts = await Self.parts(type) else { throw CocoaError(.featureUnsupported) }
    self.type = type
    root = Entity()
    root.name = "Vehicle"
    for (name, surfaces) in parts.surfaces {
      root.addChild(try await entity(name, surfaces))
    }
    for (name, wheel) in parts.wheels {
      let entity = try await entity(name, wheel.surfaces)
      entity.position = wheel.axle
      root.addChild(entity)
      wheels.append((entity, entity.orientation, wheel.radius))
    }
    for (name, mount) in parts.plates {
      let entity = ModelEntity(mesh: .generatePlane(width: mount.half.x * 2, height: mount.half.y * 2, cornerRadius: 0.008), materials: [])
      entity.name = name.rawValue
      entity.position = mount.center
      entity.orientation = simd_quatf(simd_float3x3(mount.right, mount.up, mount.facing))
      root.addChild(entity)
      plates[name] = mount
    }
    size = root.visualBounds(relativeTo: root).extents
  }

  @concurrent private static func parts(_ type: BodyType) async -> VehicleParts? { VehicleParts.make(type) }

  /// One mesh with a slot for each material.
  @concurrent nonisolated private static func mesh(_ finishes: [Finish], _ surfaces: [Finish: Mesh]) async throws -> MeshResource {
    let descriptors = finishes.enumerated().map { index, finish in
      let mesh = surfaces[finish]!
      var descriptor = MeshDescriptor(name: finish.rawValue)
      descriptor.positions = MeshBuffer(mesh.positions)
      descriptor.normals = MeshBuffer(mesh.normals)
      descriptor.primitives = .triangles(mesh.triangles)
      descriptor.materials = .allFaces(UInt32(index))
      return descriptor
    }
    return try await MeshResource(from: descriptors)
  }

  private func entity(_ name: PartName, _ surfaces: [Finish: Mesh]) async throws -> Entity {
    let finishes = Finish.allCases.filter { surfaces[$0]?.triangles.isEmpty == false }
    let mesh = try await Self.mesh(finishes, surfaces)
    // RealityKit makes materials on the main thread only, and slowly the first time. Touches get their turn in between.
    var materials: [any RealityKit.Material] = []
    for finish in finishes {
      materials.append(Surface.material(finish))
      await Task.yield()
    }
    let entity = ModelEntity(mesh: mesh, materials: materials)
    entity.name = name.rawValue
    if let slot = finishes.firstIndex(of: .paint) { painted.append((entity, [slot])) }
    if let slot = finishes.firstIndex(of: .headlight) { headlamps.append((entity, [slot])) }
    return entity
  }

  // MARK: From a file

  init(_ type: BodyType, contentsOf file: URL) async throws {
    let entity = try await Entity(contentsOf: file)
    self.type = type
    root = Entity()
    root.name = "Vehicle"
    root.addChild(entity)
    let bounds = entity.visualBounds(relativeTo: root)
    guard bounds.extents.min().isFinite, bounds.extents.min() > 0 else { throw CocoaError(.fileReadCorruptFile) }
    size = bounds.extents
    // Files are centred on the ground, whatever their origin.
    entity.position -= Point3(bounds.center.x, bounds.min.y, bounds.center.z)
    guard PartName.required(for: type).allSatisfy({ root.findEntity(named: $0.rawValue) != nil }) else { throw CocoaError(.fileReadCorruptFile) }
    for name in PartName.allCases where name.isWheel {
      guard let wheel = root.findEntity(named: name.rawValue) else { continue }
      wheels.append((wheel, wheel.orientation, max(wheel.visualBounds(relativeTo: root).extents.y / 2, 0.05)))
    }
    for name in [PartName.frontPlate, .rearPlate] {
      guard let plate = root.findEntity(named: name.rawValue) else { continue }
      let bounds = plate.visualBounds(relativeTo: root)
      plates[name] = PlateMount(
        center: bounds.center, half: Point2(bounds.extents.x, bounds.extents.y) / 2, facing: [0, 0, name == .frontPlate ? 1 : -1])
    }
    collectSurfaces(in: root)
  }

  /// Finds the paint and the headlights by name. Everything else keeps its own material.
  private func collectSurfaces(in entity: Entity) {
    if let model = entity.components[ModelComponent.self] {
      func slots(named name: String) -> [Int] { model.materials.indices.filter { model.materials[$0].name?.lowercased() == name } }
      let paint = slots(named: Finish.paint.rawValue)
      if !paint.isEmpty {
        painted.append((entity, paint))
      } else if entity.name == PartName.body.rawValue, let first = model.materials.indices.first {
        painted.append((entity, [first]))
      }
      if entity.name == PartName.headlights.rawValue || entity.parent?.name == PartName.headlights.rawValue {
        let lamps = slots(named: Finish.headlight.rawValue)
        headlamps.append((entity, lamps.isEmpty ? Array(model.materials.indices) : lamps))
      }
    }
    for child in entity.children { collectSurfaces(in: child) }
  }

  // MARK: Changing it

  func paint(_ color: RGB) {
    replace(painted, with: Surface.paint(color))
  }

  /// - Parameter level: 0 is off, 1 is full beam.
  func lightHeadlamps(_ level: Double) {
    replace(headlamps, with: Surface.headlight(level))
  }

  /// Both plates, or blank ones when there is no registration.
  func setPlates(_ registration: String) throws {
    guard let image = PlateArt.image(registration) else { return }
    let texture = try TextureResource(image: image, options: .init(semantic: .color, mipmapsMode: .allocateAndGenerateAll))
    let material = Surface.plate(texture)
    for name in plates.keys {
      guard let entity = root.findEntity(named: name.rawValue), var model = entity.components[ModelComponent.self] else { continue }
      model.materials = [material]
      entity.components.set(model)
    }
  }

  /// Where the tyres touch the ground, for their shadows.
  var wheelPlaces: [(position: Point3, radius: Float)] { wheels.map { ($0.entity.position(relativeTo: root), $0.radius) } }

  /// Moves the vehicle along its own length. The wheels turn by exactly that distance.
  func drive(to distance: Float) {
    root.position.z = distance
    for wheel in wheels { wheel.entity.orientation = simd_quatf(angle: Self.wheelAngle(distance, radius: wheel.radius), axis: [1, 0, 0]) * wheel.rest }
  }

  nonisolated static func wheelAngle(_ distance: Float, radius: Float) -> Float { distance / radius }

  private func replace(_ surfaces: [(entity: Entity, slots: [Int])], with material: any RealityKit.Material) {
    for (entity, slots) in surfaces {
      guard var model = entity.components[ModelComponent.self] else { continue }
      for slot in slots { model.materials[slot] = material }
      entity.components.set(model)
    }
  }
}
