import SwiftUI
import VehicleCore

/// A side view of a generic vehicle in the owner's paint, drawn in code. It always faces right.
public struct VehicleArt: View, Animatable {
  @Environment(\.colorScheme) private var scheme
  private let bodyType: BodyType
  private let paint: RGB
  /// How far the wheels have turned.
  private var wheelAngle: Double
  /// 0 is clean, 1 is overdue for a wash.
  private var dust: Double
  /// How far the squeegee has come, from 0 at the back to 1 at the front.
  private var wiped: Double
  /// 0 is off, 1 is full beam.
  private var headlights: Double
  private let rollsWithScroll: Bool

  /// - Parameter rollsWithScroll: Turns the wheels by the distance the vehicle moves in a horizontal scroll view.
  public init(
    _ bodyType: BodyType, paint: RGB, wheelAngle: Angle = .zero, dust: Double = 0, wiped: Double = 0,
    headlights: Double = 0, rollsWithScroll: Bool = false
  ) {
    self.bodyType = bodyType
    self.paint = paint
    self.wheelAngle = wheelAngle.degrees
    self.dust = dust
    self.wiped = wiped
    self.headlights = headlights
    self.rollsWithScroll = rollsWithScroll
  }

  nonisolated public var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
    get { .init(.init(wheelAngle, dust), .init(wiped, headlights)) }
    set {
      (wheelAngle, dust) = (newValue.first.first, newValue.first.second)
      (wiped, headlights) = (newValue.second.first, newValue.second.second)
    }
  }

  /// Width ÷ height of the drawing.
  nonisolated public static let aspectRatio = VehicleBlueprint.canvas.width / VehicleBlueprint.canvas.height
  /// Where the ground is, as a share of the height.
  nonisolated public static let groundLine = VehicleBlueprint.ground / VehicleBlueprint.canvas.height

  /// Where the headlight is, for light that reaches beyond the drawing.
  nonisolated public static func headlight(of body: BodyType) -> UnitPoint {
    let lamp = VehicleBlueprint.of(body).headlight.boundingRect
    return UnitPoint(x: lamp.midX / VehicleBlueprint.canvas.width, y: lamp.midY / VehicleBlueprint.canvas.height)
  }

  var blueprint: VehicleBlueprint { .of(bodyType) }

  public var body: some View {
    let blueprint = blueprint
    let ink = VehicleInk(paint: paint, onDark: scheme == .dark)
    ZStack {
      SketchView(sketch: blueprint.behindWheels, ink: ink)
      if blueprint.dustIsBehindWheels { film(blueprint) }
      GeometryReader { geometry in
        let scale = geometry.size.width / VehicleBlueprint.canvas.width
        ForEach(blueprint.wheels.indices, id: \.self) { index in
          let wheel = blueprint.wheels[index]
          WheelArt(style: wheel.style)
            .frame(width: wheel.radius * 2 * scale, height: wheel.radius * 2 * scale)
            .rotationEffect(.degrees(wheelAngle))
            .visualEffect { [rollsWithScroll] content, geometry in
              let moved = rollsWithScroll ? geometry.frame(in: .scrollView(axis: .horizontal)).midX : 0
              return content.rotationEffect(.radians(moved / max(geometry.size.width / 2, 1)))
            }
            .position(x: wheel.center.x * scale, y: wheel.center.y * scale)
        }
      }
      SketchView(sketch: blueprint.inFrontOfWheels, ink: ink)
      LampView(blueprint: blueprint, headlights: headlights)
      if !blueprint.dustIsBehindWheels { film(blueprint) }
    }
    .aspectRatio(Self.aspectRatio, contentMode: .fit)
    .environment(\.layoutDirection, .leftToRight)
    .accessibilityHidden(true)
  }
}

extension VehicleArt {
  @ViewBuilder private func film(_ blueprint: VehicleBlueprint) -> some View {
    if dust > 0 { DustView(area: blueprint.painted, wiped: wiped).opacity(dust) }
  }
}

private struct SketchView: View {
  let sketch: Sketch
  let ink: VehicleInk

  var body: some View {
    Canvas { context, size in
      let scale = size.width / VehicleBlueprint.canvas.width
      context.scaleBy(x: scale, y: scale)
      sketch.draw(in: context, ink)
    }
  }
}

private struct LampView: View {
  let blueprint: VehicleBlueprint
  let headlights: Double

  var body: some View {
    Canvas { context, size in
      let scale = size.width / VehicleBlueprint.canvas.width
      context.scaleBy(x: scale, y: scale)
      func lamp(_ path: Path, _ lens: Color, _ brightness: Double) {
        let box = path.boundingRect
        var glow = context
        glow.addFilter(.blur(radius: 5 + 9 * brightness))
        glow.fill(path, with: .color(lens.opacity(0.42 + 0.58 * brightness)))
        let light = lens.mix(with: .white, by: brightness)
        context.fill(path, with: .linearGradient(
          Gradient(colors: [.black, light, light.mix(with: .white, by: 0.75), light, .black, light]),
          startPoint: box.origin, endPoint: CGPoint(x: box.minX, y: box.maxY)))
        context.stroke(path, with: .color(.black.opacity(0.6)), lineWidth: 1.2)
      }
      lamp(blueprint.taillight, VehicleInk.tail, 0)
      lamp(blueprint.headlight, VehicleInk.lens, headlights)
    }
  }
}

/// A film of dust with specks, heavier near the ground.
private struct DustView: View {
  let area: Path
  let wiped: Double

  var body: some View {
    Canvas { context, size in
      let scale = size.width / VehicleBlueprint.canvas.width
      context.scaleBy(x: scale, y: scale)
      let bounds = area.boundingRect
      var dusty = context
      if wiped > 0 {
        let edge = bounds.minX + bounds.width * wiped
        dusty.clip(to: Path(CGRect(x: edge, y: 0, width: VehicleBlueprint.canvas.width, height: VehicleBlueprint.canvas.height)))
      }
      dusty.clip(to: area)
      let dust = VehicleInk.dust
      dusty.fill(
        Path(bounds),
        with: .linearGradient(
          Gradient(colors: [dust.opacity(0.25), dust.opacity(0.72)]), startPoint: CGPoint(x: 0, y: bounds.minY),
          endPoint: CGPoint(x: 0, y: bounds.maxY)))
      for speck in Self.specks {
        let point = CGPoint(x: bounds.minX + bounds.width * speck.x, y: bounds.minY + bounds.height * speck.y)
        dusty.fill(.circle(point.x, point.y, speck.size), with: .color(VehicleInk.grime.opacity(0.5)))
      }
    }
  }

  private struct Speck { let x, y, size: Double }

  /// The same specks every time, more of them low down.
  private static let specks: [Speck] = {
    var seed: UInt64 = 7
    func next() -> Double {
      seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return Double(seed >> 33) / Double(1 << 31)
    }
    return (0..<130).map { _ in Speck(x: next(), y: next().squareRoot(), size: 0.6 + next() * 1.6) }
  }()
}
