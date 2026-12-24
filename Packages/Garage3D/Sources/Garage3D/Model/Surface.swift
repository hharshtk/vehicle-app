import CoreGraphics
import DesignSystem
import RealityKit

/// The materials of a vehicle.
@MainActor
enum Surface {
  private typealias Color = PhysicallyBasedMaterial.Color

  private static func gray(_ level: CGFloat) -> Color { Color(red: level, green: level, blue: level, alpha: 1) }

  static func material(_ finish: Finish) -> any RealityKit.Material {
    var material = PhysicallyBasedMaterial()
    switch finish {
    case .paint: return paint(Paint.silver.rgb)
    case .headlight: return headlight(0)
    case .plate: break
    case .glass:
      material.baseColor.tint = Color(red: 0.045, green: 0.052, blue: 0.062, alpha: 1)
      // Any smoother, and the sun's reflection is smaller than a pixel and sparkles.
      material.roughness = 0.16
      material.clearcoat = 1.0
      material.clearcoatRoughness = 0.14
    case .trim:
      material.baseColor.tint = gray(0.115)
      material.roughness = 0.55
    case .gap:
      material.baseColor.tint = gray(0.03)
      material.roughness = 1.0
      material.specular = 0.0
      material.faceCulling = .none
    case .rubber:
      material.baseColor.tint = gray(0.10)
      material.roughness = 0.82
    case .rim:
      material.baseColor.tint = gray(0.80)
      material.metallic = 0.75
      material.roughness = 0.30
      material.faceCulling = .none
    case .hub:
      material.baseColor.tint = gray(0.42)
      material.metallic = 0.7
      material.roughness = 0.42
    case .lampGlass:
      material.baseColor.tint = Color(red: 0.30, green: 0.33, blue: 0.36, alpha: 1)
      material.metallic = 0.55
      material.roughness = 0.10
      material.clearcoat = 1.0
    case .taillight:
      material.baseColor.tint = Color(red: 0.62, green: 0.02, blue: 0.03, alpha: 1)
      material.roughness = 0.12
      material.clearcoat = 1.0
      material.emissiveColor = .init(color: Color(red: 1, green: 0.03, blue: 0.03, alpha: 1))
      material.emissiveIntensity = 0.35
    }
    return material
  }

  /// Solid paint under a clear coat.
  static func paint(_ color: RGB) -> any RealityKit.Material {
    var material = PhysicallyBasedMaterial()
    material.baseColor.tint = Color(red: color.red, green: color.green, blue: color.blue, alpha: 1)
    material.metallic = 0.0
    material.roughness = 0.5
    // Only the clear coat reflects the room. A shine below it would wash the colour out.
    material.specular = 0.15
    material.clearcoat = 1.0
    material.clearcoatRoughness = 0.05
    return material
  }

  static func headlight(_ level: Double) -> any RealityKit.Material {
    var material = PhysicallyBasedMaterial()
    material.baseColor.tint = gray(0.92)
    material.roughness = 0.2
    material.clearcoat = 1.0
    material.emissiveColor = .init(color: Color(red: 1, green: 0.98, blue: 0.94, alpha: 1))
    material.emissiveIntensity = Float(0.25 + 5 * level)
    return material
  }

  static func plate(_ texture: TextureResource) -> any RealityKit.Material {
    var material = PhysicallyBasedMaterial()
    material.baseColor = .init(tint: gray(1), texture: .init(texture))
    material.roughness = 0.55
    return material
  }
}
