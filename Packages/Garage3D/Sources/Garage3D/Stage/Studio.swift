import CoreGraphics
import DesignSystem
import Foundation
import Metal
import RealityKit
import VehicleCore

/// The one 3D scene of the app. It draws a picture only when asked, and has one model on stage at a time.
///
/// SwiftUI's `RealityView` draws all the time and cannot be paused. `RealityRenderer` draws one frame per call.
@MainActor
final class Studio {
  static let shared = Studio()

  /// A model that is ready to take the stage, and how it was last painted.
  private struct Prop {
    let model: VehicleModel
    let shadow: Entity
    var shown: (paint: RGB, plate: String, headlights: Double)?
  }

  private var renderer: RealityRenderer?
  private var starting: Task<Void, any Error>?
  private let camera = Entity()
  /// Building a model takes long enough to see, so each one is kept. After that they change places in no time.
  private var props: [BodyType: Prop] = [:]
  private var building: [BodyType: Task<Void, Never>] = [:]
  private var onStage: BodyType?
  let device = MTLCreateSystemDefaultDevice()

  /// Builds the model off the main thread. `false` when this device has no 3D, and the drawing stays.
  func prepare(_ type: BodyType) async -> Bool {
    if props[type] == nil {
      // Several stages may ask at once, for the same model or for different ones.
      let task = building[type] ?? Task { await build(type) }
      building[type] = task
      await task.value
      building[type] = nil
    }
    return props[type] != nil
  }

  private func build(_ type: BodyType) async {
    guard device != nil else { return }
    do {
      try await start()
      let model = try await VehicleModel.load(type)
      await Task.yield()
      props[type] = Prop(model: model, shadow: try StudioLight.shadow(size: model.size, wheels: model.wheelPlaces))
    } catch {
      // The drawing stays.
    }
  }

  private func start() async throws {
    guard renderer == nil else { return }
    let task = starting ?? Task { renderer = try await makeRenderer() }
    starting = task
    defer { starting = nil }
    try await task.value
  }

  private func makeRenderer() async throws -> RealityRenderer {
    let renderer = try RealityRenderer()
    renderer.lighting.resource = try await StudioLight.environment()
    renderer.lighting.intensityExponent = 0.35
    renderer.cameraSettings.colorBackground = .color(CGColor(red: 0, green: 0, blue: 0, alpha: 0))
    renderer.cameraSettings.antialiasing = .multisample4X
    let sun = DirectionalLight()
    sun.light.intensity = 700
    sun.look(at: .zero, from: [1.6, 4, 2.4], relativeTo: nil)
    camera.components.set(PerspectiveCameraComponent(near: 0.1, far: 60, fieldOfViewInDegrees: Lens.fieldOfView * 180 / .pi, fieldOfViewOrientation: .vertical))
    renderer.entities.append(contentsOf: [camera, sun])
    renderer.activeCamera = camera
    return renderer
  }

  /// Whether the next picture of this body type can be drawn right away.
  func isReady(for type: BodyType) -> Bool { props[type] != nil }

  /// One moment on stage.
  struct Scene: Equatable {
    var look: VehicleLook
    var orbit = Orbit.hero
    var headlights = 0.0
    /// How far the vehicle is from its place, along its own length.
    var distance: Float = 0
  }

  /// Whether a touch lands on a plate that faces the viewer. Small plates get a thumb-sized area.
  /// - Parameter slack: Half a thumb, as a share of the width and height of the view.
  func hasPlate(at point: Point2, slack: Point2, in scene: Scene, aspect: Float) -> Bool {
    guard let model = props[scene.look.type]?.model, let lens = lens(scene, aspect: aspect) else { return false }
    return model.plates.values.contains { lens.covers($0, point: point, slack: slack) }
  }

  func lens(_ scene: Scene, aspect: Float) -> Lens? {
    props[scene.look.type].map { Lens(scene.orbit, size: $0.model.size, aspect: aspect) }
  }

  private func takeStage(_ type: BodyType, in renderer: RealityRenderer) {
    guard onStage != type, let next = props[type] else { return }
    if let last = onStage.flatMap({ props[$0] }) {
      last.model.root.removeFromParent()
      last.shadow.removeFromParent()
    }
    renderer.entities.append(contentsOf: [next.model.root, next.shadow])
    onStage = type
  }

  /// Draws one picture. `finished` runs on a Metal thread when it is complete.
  func draw(_ scene: Scene, into texture: any MTLTexture, after seconds: TimeInterval, finished: (@Sendable () -> Void)? = nil) throws {
    let type = scene.look.type
    guard let renderer, var prop = props[type], let lens = lens(scene, aspect: Float(texture.width) / Float(max(texture.height, 1))) else {
      throw CocoaError(.featureUnsupported)
    }
    takeStage(type, in: renderer)
    let model = prop.model
    if prop.shown?.paint != scene.look.paint { model.paint(scene.look.paint) }
    if prop.shown?.plate != scene.look.plate { try model.setPlates(scene.look.plate) }
    if prop.shown?.headlights != scene.headlights { model.lightHeadlamps(scene.headlights) }
    prop.shown = (scene.look.paint, scene.look.plate, scene.headlights)
    props[type] = prop
    model.drive(to: scene.distance)
    prop.shadow.position.z = scene.distance
    camera.look(at: lens.target, from: lens.position, relativeTo: nil)
    let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture))
    try renderer.updateAndRender(deltaTime: seconds, cameraOutput: output, onComplete: { _ in finished?() })
  }
}
