import SwiftUI
import Testing
import VehicleCore
@testable import DesignSystem

@Suite("Vehicle drawings")
struct VehicleTests {
  @Test(arguments: BodyType.allCases)
  func fitsTheCanvasAndStandsOnTheGround(_ body: BodyType) {
    let blueprint = VehicleBlueprint.of(body)
    let canvas = CGRect(origin: .zero, size: VehicleBlueprint.canvas)
    #expect(canvas.contains(blueprint.painted.boundingRect))
    #expect(blueprint.wheels.count == 2)
    for wheel in blueprint.wheels { #expect(wheel.center.y + wheel.radius == VehicleBlueprint.ground) }
    #expect(canvas.minX <= blueprint.shadow.lowerBound && blueprint.shadow.upperBound <= canvas.maxX)
  }

  /// It faces right, so it drives forward when the wheels turn clockwise.
  @Test(arguments: BodyType.allCases)
  func lightsAreAtTheRightEnds(_ body: BodyType) {
    let blueprint = VehicleBlueprint.of(body)
    #expect(blueprint.headlight.boundingRect.midX > blueprint.taillight.boundingRect.midX)
  }

  @Test(arguments: Paint.allCases)
  func thePaintStandsOutFromTheWall(_ paint: Paint) {
    let stage = StageColors(paint: paint.rgb)
    #expect(paint.rgb.contrast(with: stage.wall.light) > 1.25, "\(paint) in light mode")
    #expect(paint.rgb.contrast(with: stage.wall.dark) > 1.25, "\(paint) in dark mode")
  }

  @Test func readsPathText() {
    let path = Path(svg: "M 0 0 L 10 0 C 10 5 10 5 10 10 Q 5 10 0 10 Z")
    #expect(path.boundingRect == CGRect(x: 0, y: 0, width: 10, height: 10))
  }
}
