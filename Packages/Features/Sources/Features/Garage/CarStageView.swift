import DesignSystem
import SwiftUI
import VehicleCore

/// Shared by Garage, vehicle setup and details. Only the visible scene can own a renderer.
struct CarStageView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.scenePhase) private var scenePhase
  @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
  @State private var visible = false
  let type: BodyType
  let paint: RGB
  var dust = 0.0
  /// 0 is off, 1 is full beam.
  var headlights = 0.0
  var active = true
  var collapsesOnScroll = false

  var body: some View {
    GeometryReader { proxy in
      let size = proxy.size
      let ground = size.height * 0.72
      let width = min(size.width * (type == .hatchback ? 1.08 : 0.94), size.height * 1.78, 640)
      ZStack {
        StageBackdrop(StageColors(paint: paint), floor: size.height - ground)
          .animation(Motion.count.animation(reduceMotion: reduceMotion), value: paint)
        let still = StudioIllustration(type: type, paint: paint, dust: dust, headlights: headlights)
          .frame(width: width, height: width / VehicleArt.aspectRatio)
          // Body and wheels move as one, also when the stage changes its size halfway through an animation.
          .geometryGroup()
          .position(x: size.width / 2, y: ground - width / VehicleArt.aspectRatio * (VehicleArt.groundLine - 0.5))
        ZStack {
          if active, visible, !reduceMotion, !lowPower, scenePhase == .active,
            let url = Bundle.main.url(forResource: "Car_\(type.rawValue)", withExtension: "usdz") {
            StudioModelView(url: url, paint: paint) { still }
              .id(url)
          } else {
            still
              .id(paint)
              .transition(reduceMotion ? .opacity : .asymmetric(
                insertion: .modifier(active: PaintMask(progress: 0), identity: PaintMask(progress: 1)),
                removal: .modifier(active: PaintMask(progress: 1, reverse: true), identity: PaintMask(progress: 0, reverse: true))))
              .animation(Motion.count.animation(reduceMotion: reduceMotion), value: paint)
          }
        }
        .frame(width: size.width, height: size.height)
        .visualEffect { [reduceMotion, collapsesOnScroll] content, geometry in
          let offset = max(0, -geometry.frame(in: .scrollView).minY)
          let progress = reduceMotion || !collapsesOnScroll ? 0 : min(1, offset / max(geometry.size.height, 1))
          return content.scaleEffect(1 - 0.25 * progress)
            .offset(y: geometry.size.height * progress * 0.14)
        }
      }
      .frame(width: size.width, height: size.height)
      .clipped()
    }
    .onAppear { visible = true }
    .onDisappear { visible = false }
    .onScrollVisibilityChange(threshold: 0.01) { visible = $0 }
    .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
      lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    }
  }
}

struct PaintMask: ViewModifier, Animatable {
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

private struct StudioIllustration: View {
  let type: BodyType
  let paint: RGB
  @Environment(\.colorScheme) private var scheme
  let dust: Double
  let headlights: Double

  var body: some View {
    let art = VehicleArt(type, paint: paint, dust: dust, headlights: headlights)
    VehicleStand(art)
      .background {
        art.mask {
          LinearGradient(colors: [.clear, .white.opacity(0.045), .white.opacity(scheme == .dark ? 0.30 : 0.20)],
            startPoint: .init(x: 0.5, y: 0.44), endPoint: .init(x: 0.5, y: VehicleArt.groundLine))
        }
        .blur(radius: 2.4)
        .scaleEffect(x: 1, y: -0.72, anchor: UnitPoint(x: 0.5, y: VehicleArt.groundLine))
      }
      .overlay { HeadlightGlow(lamp: VehicleArt.headlight(of: type)).opacity(headlights) }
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
