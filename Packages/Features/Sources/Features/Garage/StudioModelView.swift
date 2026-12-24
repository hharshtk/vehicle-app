import DesignSystem
import RealityKit
import SwiftUI

/// USDZ files use Y up and face +Z. The illustration stays in place if an asset cannot be decoded.
struct StudioModelView<Still: View>: View {
  let url: URL
  let paint: RGB
  @ViewBuilder let still: Still
  @State private var scene: StudioScene?
  @State private var previousFinish: Entity?
  @State private var sweep: CGFloat = 0
  @State private var dragStart: Float?
  @State private var lastDrag = 0

  var body: some View {
    ZStack {
      if let scene {
        GeometryReader { proxy in
          let aspect = Float(proxy.size.width / max(proxy.size.height, 1))
          Ellipse().fill(.black.opacity(0.8))
            .frame(width: proxy.size.width * 0.82, height: proxy.size.height * 0.06)
            .blur(radius: 9)
            .position(x: proxy.size.width / 2, y: proxy.size.height * 0.72)
          RealityView { content in
            content.camera = .virtual
            content.add(scene.root)
          } update: { _ in
            scene.frame(aspect: aspect)
          } placeholder: {
            still
          }
          .overlay {
            if let previousFinish {
              RealityView { content in
                content.camera = .virtual
                content.add(previousFinish)
              }
              .id(previousFinish.id)
              .modifier(PaintMask(progress: sweep, reverse: true))
              .allowsHitTesting(false)
            }
          }
          .task(id: paint) {
            // A short-lived clone shares the loaded meshes and textures during the paint wipe.
            guard let previous = scene.repaint(paint) else { return }
            sweep = 0
            previousFinish = previous
            await Task.yield()
            withAnimation(Motion.count.animation(reduceMotion: false)) { sweep = 1 }
            do { try await Task.sleep(for: .seconds(Motion.count.duration)) } catch { return }
            previousFinish = nil
          }
          .mask {
            LinearGradient(colors: [.white, .clear], startPoint: .init(x: 0.5, y: 0.79), endPoint: .bottom)
          }
          .contentShape(.rect)
          .simultaneousGesture(orbit(scene, width: proxy.size.width))
        }
        .task(id: lastDrag) {
          guard lastDrag > 0 else { return }
          do { try await Task.sleep(for: .seconds(3)) } catch { return }
          if dragStart == nil { scene.turn(to: StudioScene.hero, duration: 0.7) }
        }
      } else {
        still
      }
    }
    .task(id: url) {
      guard let loaded = try? await StudioScene(url: url), !Task.isCancelled else { return }
      loaded.finish(paint)
      withAnimation(.easeIn(duration: 0.2)) { scene = loaded }
    }
  }

  private func orbit(_ scene: StudioScene, width: CGFloat) -> some Gesture {
    DragGesture(minimumDistance: 12)
      .onChanged { value in
        let delta = value.translation
        guard dragStart != nil || abs(delta.width) > abs(delta.height) else { return }
        previousFinish = nil
        let start = dragStart ?? scene.angle
        dragStart = start
        scene.turn(to: start + Float(delta.width / max(width, 1)) * .pi, duration: 0)
      }
      .onEnded { value in
        guard dragStart != nil else { return }
        dragStart = nil
        let travel = (value.predictedEndTranslation.width - value.translation.width) / max(width, 1)
        scene.turn(to: scene.angle + Float(min(max(travel, -0.65), 0.65)) * .pi, duration: 0.45)
        lastDrag += 1
      }
  }
}

@MainActor
private final class StudioScene {
  static let hero: Float = .pi * 0.30
  let root = Entity()
  private let pivot = Entity()
  private let camera = PerspectiveCamera()
  private var painted: [(Entity, [Int])] = []
  private var current: RGB?
  private let height: Float

  init(url: URL) async throws {
    let model = try await Entity(contentsOf: url)
    let bounds = model.visualBounds(relativeTo: nil)
    let length = max(bounds.extents.x, bounds.extents.z)
    guard length.isFinite, length > 0, bounds.extents.y.isFinite, bounds.extents.y > 0 else { throw CocoaError(.fileReadCorruptFile) }
    let scale = 2 / length
    height = bounds.extents.y * scale
    model.scale *= scale
    model.position = (model.position - [bounds.center.x, bounds.min.y, bounds.center.z]) * scale
    let reflection = model.clone(recursive: true)
    let floor = Entity()
    floor.scale = [1, -0.65, 1]
    floor.components.set(OpacityComponent(opacity: 0.13))
    floor.addChild(reflection)
    pivot.addChild(floor)
    pivot.addChild(model)
    root.addChild(pivot)
    root.addChild(camera)
    prepare(model)
    prepare(reflection)
    turn(to: Self.hero, duration: 0)

    let key = DirectionalLight()
    key.light.intensity = 1600
    key.look(at: .zero, from: [-1, 4, 2], relativeTo: nil)
    root.addChild(key)
    if let environment = try? await Self.studioLight() {
      root.components.set(ImageBasedLightComponent(source: .single(environment), intensityExponent: 1.6))
      pivot.components.set(ImageBasedLightReceiverComponent(imageBasedLight: root))
    }
  }

  /// A wide overhead softbox and two narrow strip lights in an equirectangular environment.
  private static func studioLight() async throws -> EnvironmentResource? {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = UIGraphicsImageRenderer(size: CGSize(width: 512, height: 256), format: format).image { context in
      UIColor(white: 0.16, alpha: 1).setFill()
      context.fill(CGRect(x: 0, y: 0, width: 512, height: 256))
      UIColor.white.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 512, height: 58))
      context.fill(CGRect(x: 80, y: 85, width: 170, height: 10))
      context.fill(CGRect(x: 355, y: 94, width: 120, height: 6))
    }
    guard let cgImage = image.cgImage else { return nil }
    return try await EnvironmentResource(equirectangular: cgImage)
  }

  func frame(aspect: Float) {
    let width = max(2.65, height * 1.8 * aspect)
    camera.camera = .init(fieldOfViewInDegrees: 2 * atan(width / 14) * 180 / .pi, fieldOfViewOrientation: .horizontal)
    let center = width / max(0.1, aspect) * 0.22
    camera.look(at: [0, center, 0], from: [0, center + 0.6, 7], relativeTo: nil)
  }

  var angle: Float {
    let direction = pivot.orientation.act([0, 0, 1])
    return atan2(direction.x, direction.z)
  }

  func turn(to angle: Float, duration: TimeInterval) {
    let target = Transform(rotation: simd_quatf(angle: angle, axis: [0, 1, 0]))
    pivot.stopAllAnimations()
    if duration == 0 { pivot.transform = target }
    else { pivot.move(to: target, relativeTo: root, duration: duration, timingFunction: .easeOut) }
  }

  /// Keep wheels, optics, interiors and unrecognised materials authored by the supplier.
  private func prepare(_ entity: Entity) {
    if var model = entity.components[ModelComponent.self] {
      var slots: [Int] = []
      for index in model.materials.indices {
        let material = model.materials[index]
        let name = (entity.name + " " + (material.name ?? "")).lowercased()
        if ["lamp", "light", "wheel", "tire", "tyre", "rim"].contains(where: name.contains) { continue }
        if ["glass", "window", "windshield"].contains(where: name.contains) {
          var glass = PhysicallyBasedMaterial()
          glass.baseColor.tint = UIColor(white: 0.09, alpha: 1)
          glass.roughness = 0.1
          glass.metallic = 0.45
          model.materials[index] = glass
        } else if ["paint", "bodywork", "body_paint", "carbody", "car_body"].contains(where: name.contains)
          || entity.name.lowercased() == "body" || material.name?.lowercased() == "body" {
          slots.append(index)
        }
      }
      if !slots.isEmpty { painted.append((entity, slots)) }
      entity.components.set(model)
    }
    for child in entity.children { prepare(child) }
  }

  func repaint(_ paint: RGB) -> Entity? {
    guard current != paint, !painted.isEmpty else { return nil }
    let old = root.clone(recursive: true)
    finish(paint)
    return old
  }

  func finish(_ paint: RGB) {
    guard current != paint else { return }
    current = paint
    var finish = PhysicallyBasedMaterial()
    finish.baseColor.tint = UIColor(Color(paint))
    finish.metallic = 0.55
    finish.roughness = 0.24
    finish.clearcoat = 1.0
    finish.clearcoatRoughness = 0.1
    for (entity, slots) in painted {
      guard var model = entity.components[ModelComponent.self] else { continue }
      for index in slots { model.materials[index] = finish }
      entity.components.set(model)
    }
  }
}
