import CoreGraphics
import Foundation
import RealityKit

/// The light of a photo studio and the shadow on its floor, both drawn here.
@MainActor
enum StudioLight {
  /// A large softbox overhead and a long strip on each side, in a dim room. The paint reflects their shapes.
  static func environment() async throws -> EnvironmentResource {
    let (width, height) = (512, 256)
    var pixels = [Float](repeating: 1, count: width * height * 4)
    for row in 0..<height {
      for column in 0..<width {
        let (around, up) = ((Float(column) + 0.5) / Float(width) * 2 * .pi, (0.5 - (Float(row) + 0.5) / Float(height)) * .pi)
        let direction = Point3(sin(around) * cos(up), sin(up), cos(around) * cos(up))
        let light = brightness(toward: direction)
        for channel in 0..<3 { pixels[(row * width + column) * 4 + channel] = light }
      }
    }
    let data = pixels.withUnsafeBytes { Data($0) }
    // Lamps are many times brighter than the room, which eight bits cannot hold.
    guard let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB), let provider = CGDataProvider(data: data as CFData),
      let image = CGImage(
        width: width, height: height, bitsPerComponent: 32, bitsPerPixel: 128, bytesPerRow: width * 16, space: space,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
        provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    else { throw CocoaError(.featureUnsupported) }
    return try await EnvironmentResource(equirectangular: image)
  }

  private static func brightness(toward direction: Point3) -> Float {
    // The room is lighter above than below, so round shapes read as round.
    var light = 0.10 + 0.34 * smooth(-0.35, 0.9, direction.y)
    if direction.y > 0.05 {
      // The softbox hangs three metres up, two metres wide and five long.
      let hit = Point2(direction.x, direction.z) / direction.y * 3
      light += 3.0 * (1 - smooth(0.85, 1.35, abs(hit.x))) * (1 - smooth(2.1, 3.0, abs(hit.y)))
    }
    // The strips stand along both sides, at the height of the shoulder line.
    let (sideways, along) = (abs(direction.x), direction.z / max(abs(direction.x), 0.001))
    let height = direction.y / max(sideways, 0.001)
    if sideways > 0.2 {
      light += 1.7 * smooth(0.08, 0.30, height) * (1 - smooth(0.36, 0.66, height)) * (1 - smooth(0.9, 1.5, abs(along)))
    }
    // A wide, weak light in front and behind keeps the lamps and plates readable.
    light += 0.55 * smooth(0.55, 0.95, abs(direction.z)) * smooth(-0.1, 0.25, direction.y)
    return light
  }

  /// A soft shadow under the body and a darker one where each tyre touches the ground.
  static func shadow(size: Point3, wheels: [(position: Point3, radius: Float)]) throws -> ModelEntity {
    let plane = Point2(size.x * 1.9, size.z * 1.45)
    let (columns, rows) = (160, 320)
    let half = Point2(size.x, size.z) / 2
    let image = try picture(columns, rows) { column, row in
      let place = Point2((Float(column) + 0.5) / Float(columns) - 0.5, (Float(row) + 0.5) / Float(rows) - 0.5) * plane
      let beyond = abs(place) - half * Point2(0.62, 0.80)
      let distance = length(max(beyond, Point2.zero)) + min(max(beyond.x, beyond.y), 0)
      var dark = 0.88 * pow(1 - smooth(-0.30, 0.62, distance), 1.6)
      for wheel in wheels {
        let offset = (place - Point2(wheel.position.x, wheel.position.z)) / Point2(0.19, wheel.radius * 0.72)
        dark = 1 - (1 - dark) * (1 - 0.72 * exp(-dot(offset, offset) * 1.4))
      }
      return dark
    }
    let texture = try TextureResource(image: image, options: .init(semantic: .color))
    var material = UnlitMaterial(applyPostProcessToneMap: false)
    material.color = .init(tint: .init(red: 1, green: 1, blue: 1, alpha: 1), texture: .init(texture))
    material.blending = .transparent(opacity: 1.0)
    let entity = ModelEntity(mesh: .generatePlane(width: plane.x, depth: plane.y), materials: [material])
    entity.name = "Shadow"
    entity.position.y = 0.002
    return entity
  }

  /// Black that is see-through to a different degree in each place.
  private static func picture(_ width: Int, _ height: Int, _ alpha: (Int, Int) -> Float) throws -> CGImage {
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    for row in 0..<height {
      for column in 0..<width {
        bytes[(row * width + column) * 4 + 3] = UInt8((alpha(column, row) * 255).rounded())
      }
    }
    guard let space = CGColorSpace(name: CGColorSpace.sRGB), let data = CGDataProvider(data: Data(bytes) as CFData),
      let image = CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    else { throw CocoaError(.featureUnsupported) }
    return image
  }
}
