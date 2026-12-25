import CoreGraphics
import DesignSystem
import Metal
import VehicleCore

/// A still of the owner's vehicle from the side, for places too small for a stage.
@MainActor
public enum VehiclePicture {
  private struct Key: Hashable {
    let type: BodyType
    let paint: String
  }

  private static var made: [Key: CGImage] = [:]
  /// Large enough for a picture 100 points wide.
  private static let size = (width: 560, height: 420)

  /// It faces right, and ends where the vehicle does: the wheels touch the lower edge.
  ///
  /// - Returns: `nil` when this device has no 3D. Use the drawing then.
  public static func side(_ type: BodyType, paint: RGB) async -> CGImage? {
    let key = Key(type: type, paint: paint.hex)
    if let image = made[key] { return image }
    guard let image = await draw(VehicleLook(type: type, paint: paint)) else { return nil }
    // A garage has few vehicles. Trying out paints must not fill the memory.
    if made.count > 12 { made.removeAll() }
    made[key] = image
    return image
  }

  private static func draw(_ look: VehicleLook) async -> CGImage? {
    let studio = Studio.shared
    guard await studio.prepare(look.type), let device = studio.device else { return nil }
    let description = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: size.width, height: size.height, mipmapped: false)
    description.usage = [.renderTarget, .shaderRead]
    description.storageMode = .shared
    guard let texture = device.makeTexture(descriptor: description) else { return nil }
    let scene = Studio.Scene(look: look, orbit: Orbit(yaw: -.pi / 2, pitch: 0.05, zoom: 1))
    // Textures and shaders arrive over the first few pictures.
    for _ in 0..<4 {
      let isDrawn = await withCheckedContinuation { done in
        do { try studio.draw(scene, into: texture, after: 1 / 60) { done.resume(returning: true) } } catch { done.resume(returning: false) }
      }
      guard isDrawn else { return nil }
    }
    let row = size.width * 4
    var bytes = [UInt8](repeating: 0, count: row * size.height)
    texture.getBytes(&bytes, bytesPerRow: row, from: MTLRegionMake2D(0, 0, size.width, size.height), mipmapLevel: 0)
    guard let frame = solidFrame(bytes, row: row) else { return nil }
    return bytes.withUnsafeMutableBytes { buffer in
      CGContext(
        data: buffer.baseAddress, width: size.width, height: size.height, bitsPerComponent: 8, bytesPerRow: row,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
    }?.cropping(to: frame)
  }

  /// Where the vehicle itself is. Its shadow is see-through and does not count.
  private static func solidFrame(_ bytes: [UInt8], row: Int) -> CGRect? {
    var (left, right, top, bottom) = (size.width, -1, size.height, -1)
    for y in 0..<size.height {
      for x in 0..<size.width where bytes[y * row + x * 4 + 3] > 240 {
        (left, right) = (min(left, x), max(right, x))
        (top, bottom) = (min(top, y), max(bottom, y))
      }
    }
    guard right > left, bottom > top else { return nil }
    return CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
  }
}
