import DesignSystem
import SwiftUI
import VehicleCore

/// The vehicle as a drawing from the side. It stands in while a model loads, and for body types without one.
public struct DrawnStage: VehicleStage {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorScheme) private var scheme
  private let look: VehicleLook
  private let headlights: Double

  public static func canShow(_ type: BodyType) -> Bool { true }

  public init(_ look: VehicleLook, headlights: Double, control: StageControl) {
    (self.look, self.headlights) = (look, headlights)
  }

  public var body: some View {
    GeometryReader { proxy in
      let size = proxy.size
      let ground = size.height * 0.72
      let width = min(size.width * (look.type == .hatchback ? 1.08 : 0.94), size.height * 1.78, 640)
      ZStack {
        drawing
          .id(look.paint)
          .transition(reduceMotion ? .opacity : .asymmetric(
            insertion: .modifier(active: PaintMask(progress: 0), identity: PaintMask(progress: 1)),
            removal: .modifier(active: PaintMask(progress: 1, reverse: true), identity: PaintMask(progress: 0, reverse: true))))
          .animation(Motion.count.animation(reduceMotion: reduceMotion), value: look.paint)
      }
      .frame(width: width, height: width / VehicleArt.aspectRatio)
      // Body and wheels move as one, also when the stage changes its size halfway through an animation.
      .geometryGroup()
      .position(x: size.width / 2, y: ground - width / VehicleArt.aspectRatio * (VehicleArt.groundLine - 0.5))
    }
  }

  private var drawing: some View {
    let art = VehicleArt(look.type, paint: look.paint, dust: look.dust, headlights: headlights)
    return VehicleStand(art)
      .background {
        art.mask {
          LinearGradient(colors: [.clear, .white.opacity(0.045), .white.opacity(scheme == .dark ? 0.30 : 0.20)],
            startPoint: .init(x: 0.5, y: 0.44), endPoint: .init(x: 0.5, y: VehicleArt.groundLine))
        }
        .blur(radius: 2.4)
        .scaleEffect(x: 1, y: -0.72, anchor: UnitPoint(x: 0.5, y: VehicleArt.groundLine))
      }
      .overlay { HeadlightGlow(lamp: VehicleArt.headlight(of: look.type)).opacity(headlights) }
  }
}

/// Uncovers the new paint from back to front.
private struct PaintMask: ViewModifier, Animatable {
  var progress: CGFloat
  var reverse = false
  nonisolated var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  func body(content: Content) -> some View {
    content.mask {
      LinearGradient(
        colors: reverse ? [.clear, .black] : [.black, .clear], startPoint: UnitPoint(x: progress * 1.2 - 0.2, y: 0.5),
        endPoint: UnitPoint(x: progress * 1.2, y: 0.5))
    }
  }
}

/// Light around the lamp and on the floor in front of it. The drawing itself ends at its own edges.
private struct HeadlightGlow: View {
  @Environment(\.colorScheme) private var scheme
  let lamp: UnitPoint

  var body: some View {
    GeometryReader { proxy in
      let size = proxy.size
      let light = Color.white
      let strength = scheme == .dark ? 1.0 : 0.9
      Ellipse()
        .fill(EllipticalGradient(colors: [light.opacity(0.9 * strength), light.opacity(0.28 * strength), .clear]))
        .frame(width: size.width * 0.34, height: size.width * 0.20)
        .position(x: size.width * lamp.x, y: size.height * lamp.y)
      Ellipse()
        .fill(EllipticalGradient(colors: [light.opacity(0.42 * strength), .clear]))
        .frame(width: size.width * 0.5, height: size.height * 0.16)
        .position(x: size.width * (lamp.x + 0.08), y: size.height * VehicleArt.groundLine)
    }
    .blendMode(scheme == .dark ? .plusLighter : .normal)
    .environment(\.layoutDirection, .leftToRight)
    .allowsHitTesting(false)
  }
}
