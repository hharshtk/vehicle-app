import SwiftUI

/// One wheel, drawn once and then only rotated.
struct WheelArt: View {
  let style: VehicleBlueprint.Wheel.Style

  var body: some View {
    Canvas { context, size in
      let radius = size.width / 2
      context.translateBy(x: radius, y: radius)
      context.scaleBy(x: radius / 100, y: radius / 100)
      draw(in: context)
    }
  }

  private func draw(in context: GraphicsContext) {
    let tyre = VehicleInk.tyre
    let tread = VehicleInk.tread
    let rim = VehicleInk.rim
    let rimShade = VehicleInk.rimShade
    let gap = VehicleInk.gap

    func circle(_ radius: CGFloat, _ color: Color) { context.fill(.circle(0, 0, radius), with: .color(color)) }
    func ring(_ radius: CGFloat, _ width: CGFloat, _ color: Color) {
      context.stroke(.circle(0, 0, radius), with: .color(color), lineWidth: width)
    }
    func spokes(_ count: Int, _ path: Path, _ color: Color, offset: Double = 0) {
      for index in 0..<count {
        var turned = context
        turned.rotate(by: .degrees(Double(index) * 360 / Double(count) + offset))
        turned.fill(path, with: .color(color))
      }
    }

    context.fill(.circle(0, 0, 100), with: .radialGradient(
      Gradient(colors: [tyre, tyre, tread, tyre, .black]), center: .zero, startRadius: 53, endRadius: 100))
    ring(98, 2, tread)
    switch style {
    case .alloy:
      ring(91, 1.5, tread)
      ring(80, 2, .black)
      circle(75, rimShade)
      circle(70, gap)
      ring(50, 18, tread)
      ring(54, 1.5, rimShade)
      let spoke = Path(svg: "M -13 -12 L -29 -70 L -17 -70 L 0 -22 L 17 -70 L 29 -70 L 13 -12 Z")
      spokes(5, spoke, rimShade, offset: 3)
      spokes(5, spoke, rim)
      spokes(5, Path(svg: "M 4 -20 L 17 -70 L 22 -70 L 9 -18 Z"), gap)
      ring(72, 3, rim)
      circle(20, rimShade)
      circle(15, tread)
      ring(12, 2, rim)
      circle(7, gap)
    case .rugged:
      spokes(24, Path(svg: "M -5 -100 L 5 -100 L 4 -90 L -4 -90 Z"), tread)
      ring(82, 4, tread)
      circle(64, rimShade)
      circle(58, gap)
      spokes(6, Path(svg: "M -10 -12 L -15 -60 L 15 -60 L 10 -12 Z"), rim)
      ring(61, 6, rim)
      circle(20, rimShade)
      circle(12, gap)
    case .van:
      ring(90, 4, tread)
      circle(66, rim)
      spokes(8, Path(svg: "M -6 -34 C -6 -44 6 -44 6 -34 C 6 -28 -6 -28 -6 -34 Z"), gap)
      ring(54, 3, rimShade)
      circle(18, rimShade)
      circle(10, gap)
    case .spoked:
      circle(84, gap.opacity(0))
      ring(78, 7, rimShade)
      context.fill(
        Path { path in
          path.addPath(.circle(0, 0, 74))
        }, with: .color(tread))
      spokes(5, Path(svg: "M -12 -14 L -7 -76 L 7 -76 L 12 -14 Z"), rim)
      ring(76, 6, rim)
      ring(40, 7, rimShade)
      circle(18, rim)
      circle(9, gap)
    case .scooter:
      ring(88, 4, tread)
      circle(62, gap)
      spokes(5, Path(svg: "M -11 -10 L -15 -60 L 15 -60 L 11 -10 Z"), rim)
      ring(60, 7, rim)
      circle(20, rimShade)
      circle(10, gap)
    }
    context.fill(.circle(0, 0, 100), with: .linearGradient(
      Gradient(colors: [.black.opacity(0.6), .white.opacity(0.14), .clear, .black.opacity(0.45), .clear]),
      startPoint: CGPoint(x: -40, y: -100), endPoint: CGPoint(x: 40, y: 100)))
  }
}
