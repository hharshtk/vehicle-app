import CoreGraphics
import DesignSystem
import Foundation
import Metal
import RealityKit
import VehicleCore

/// The one 3D scene of the app. It draws a picture only when asked, and holds one model at a time.
///
/// SwiftUI's `RealityView` draws all the time and cannot be paused. `RealityRenderer` draws one frame per call.
@MainActor
final class Studio {
  static let shared = Studio()

  private var renderer: RealityRenderer?
  private let camera = Entity()
  private(set) var model: VehicleModel?
  private var shadow: Entity?
  private var loading: (type: BodyType, task: Task<Bool, Never>)?
  private var shown: (paint: RGB, plate: String, headlights: Double)?
  let device = MTLCreateSystemDefaultDevice()

  /// Builds the model off the main thread. `false` when this device or body type has no 3D, and the drawing stays.
  func prepare(_ type: BodyType) async -> Bool {
    if model?.type == type { return true }
    if let loading, loading.type == type { return await loading.task.value }
    loading?.task.cancel()
    let task = Task { await load(type) }
    loading = (type, task)
    let isReady = await task.value
    if loading?.type == type { loading = nil }
    return isReady
  }

  private func load(_ type: BodyType) async -> Bool {
    guard device != nil, VehicleModel.isAvailable(type) else { return false }
    do {
      let renderer: RealityRenderer
      if let known = self.renderer { renderer = known } else { renderer = try await makeRenderer() }
      let model = try await VehicleModel.load(type)
      guard !Task.isCancelled else { return false }
      await Task.yield()
      let shadow = try StudioLight.shadow(size: model.size, wheels: model.wheelPlaces)
      self.model?.root.removeFromParent()
      self.shadow?.removeFromParent()
      renderer.entities.append(contentsOf: [model.root, shadow])
      (self.renderer, self.model, self.shadow, shown) = (renderer, model, shadow, nil)
      return true
    } catch {
      return false
    }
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
  func isReady(for type: BodyType) -> Bool { model?.type == type }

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
    guard let model, let lens = lens(scene, aspect: aspect) else { return false }
    return model.plates.values.contains { lens.covers($0, point: point, slack: slack) }
  }

  func lens(_ scene: Scene, aspect: Float) -> Lens? {
    model.map { Lens(scene.orbit, size: $0.size, aspect: aspect) }
  }

  /// Draws one picture. `finished` runs on a Metal thread when it is complete.
  func draw(_ scene: Scene, into texture: any MTLTexture, after seconds: TimeInterval, finished: (@Sendable () -> Void)? = nil) throws {
    guard let renderer, let model, model.type == scene.look.type, let lens = lens(scene, aspect: Float(texture.width) / Float(max(texture.height, 1))) else {
      throw CocoaError(.featureUnsupported)
    }
    if shown?.paint != scene.look.paint { model.paint(scene.look.paint) }
    if shown?.plate != scene.look.plate { try model.setPlates(scene.look.plate) }
    if shown?.headlights != scene.headlights { model.lightHeadlamps(scene.headlights) }
    shown = (scene.look.paint, scene.look.plate, scene.headlights)
    model.drive(to: scene.distance)
    shadow?.position.z = scene.distance
    camera.look(at: lens.target, from: lens.position, relativeTo: nil)
    let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture))
    try renderer.updateAndRender(deltaTime: seconds, cameraOutput: output, onComplete: { _ in finished?() })
  }
}
