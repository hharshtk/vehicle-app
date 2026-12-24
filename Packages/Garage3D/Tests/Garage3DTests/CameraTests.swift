import Foundation
import Testing
import simd
@testable import Garage3D

@Suite struct CameraTests {
  /// About the size of the hatchback.
  private let size = Point3(1.86, 1.50, 3.85)

  private var views: [Orbit] {
    stride(from: Float(-7), through: 7, by: 0.35).flatMap { yaw in
      [Float(-9), 0, 0.3, 1, 9].flatMap { pitch in [Float(0), 1, 1.7, 2.4, 50].map { Orbit(yaw: yaw, pitch: pitch, zoom: $0) } }
    }
  }

  @Test(arguments: [Float(0.45), 1, 1.35, 2.2]) func neverUnderTheFloorOrInTheBody(aspect: Float) {
    for orbit in views {
      let eye = Lens(orbit, size: size, aspect: aspect).position
      #expect(eye.y > 0.1)
      // Outside the box around the vehicle, with room for the near edge of the picture.
      let beyond = max(abs(eye.x) - size.x / 2, max(eye.y - size.y, abs(eye.z) - size.z / 2))
      #expect(beyond > 0.12)
    }
  }

  @Test func strangeNumbersDoNotReachTheCamera() {
    let orbit = Orbit(yaw: .nan, pitch: .infinity, zoom: .nan)
    #expect(orbit.yaw == 0)
    #expect(Orbit.pitchRange.contains(orbit.pitch))
    #expect(Orbit.zoomRange.contains(orbit.zoom))
  }

  @Test(arguments: [Float(1), 1.2, 1.35, 1.9]) func theWholeVehicleFitsFromEverySide(aspect: Float) throws {
    for step in 0..<24 {
      let lens = Lens(Orbit(yaw: Float(step) / 24 * 2 * .pi, pitch: 0.16, zoom: 1), size: size, aspect: aspect)
      // A car is rounder than its box, so the corners are taken in a little.
      for x in [-0.42, 0.42] as [Float] {
        for z in [-0.47, 0.47] as [Float] {
          for y in [0, 0.9] as [Float] {
            let point = try #require(lens.project(Point3(x, y, z) * size))
            #expect((0...1).contains(point.x) && (0...1).contains(point.y), "\(step) \(point)")
          }
        }
      }
    }
  }

  @Test func sidesAreTheDrivers() {
    #expect(Orbit(yaw: 0, pitch: 0.1, zoom: 1).side == .front)
    #expect(Orbit(yaw: .pi / 2, pitch: 0.1, zoom: 1).side == .left)
    #expect(Orbit(yaw: .pi, pitch: 0.1, zoom: 1).side == .rear)
    #expect(Orbit(yaw: -.pi / 2, pitch: 0.1, zoom: 1).side == .right)
    #expect(Orbit(yaw: 4 * .pi + 0.1, pitch: 0.1, zoom: 1).side == .front)
    #expect(Orbit.hero.side == .frontRight)
    #expect(Orbit.hero.mirrored.side == .frontLeft)
  }

  @Test func platesAreTouchedOnlyWhereTheyShow() throws {
    let plates = try #require(VehicleParts.make(.hatchback)).plates
    let front = try #require(plates[.frontPlate])
    let rear = try #require(plates[.rearPlate])
    let slack = Point2(0.05, 0.05)
    let lens = Lens(Orbit(yaw: 0, pitch: 0.1, zoom: 1), size: size, aspect: 1.35)
    let place = try #require(lens.project(front.center))
    #expect(lens.covers(front, point: place, slack: slack))
    #expect(!lens.covers(front, point: place + Point2(0, -0.3), slack: slack))
    #expect(!lens.covers(rear, point: try #require(lens.project(rear.center)), slack: slack))
  }
}

@Suite struct MotionTests {
  /// Runs until nothing moves. Returns the seconds that took.
  private func settle(_ motion: inout StageMotion, limit: Double = 8) -> Double {
    var time = 0.0
    while motion.isMoving, time < limit {
      motion.advance(1 / 60)
      time += 1 / 60
    }
    return time
  }

  private let start = StageMotion(paint: .init(red: 1, green: 0, blue: 0))

  @Test func everythingComesToRest() {
    var motion = start
    #expect(!motion.isMoving)
    motion.arrive()
    motion.light(1)
    motion.repaint(.init(red: 0, green: 0, blue: 1))
    motion.release(yaw: 6, pitch: 1)
    #expect(motion.isMoving)
    #expect(settle(&motion) < 3)
    #expect(motion.distance == 0)
    #expect(motion.headlights == 1)
    #expect(motion.paint == .init(red: 0, green: 0, blue: 1))
  }

  @Test func resetTakesTheShortWayBack() {
    var motion = start
    motion.turn(yaw: 5 * .pi, pitch: 0.4)
    motion.zoom(to: 2)
    let before = motion.orbit.yaw
    motion.move(to: .hero)
    #expect(settle(&motion) < 1.5)
    #expect(abs(motion.orbit.yaw - before) <= .pi + 0.01)
    #expect(motion.orbit.side == Orbit.hero.side)
    #expect(motion.orbit.zoom == 1)
  }

  @Test func aFingerStopsTheTurn() {
    var motion = start
    motion.release(yaw: 6, pitch: 0)
    motion.advance(1 / 60)
    motion.turn(yaw: 0.1, pitch: 0)
    #expect(!motion.isMoving)
  }

  @Test func stepsVisitEverySide() {
    var motion = start
    var seen: Set<Orbit.Side> = []
    for _ in 0..<8 {
      motion.step(1)
      motion.finish()
      seen.insert(motion.orbit.side)
    }
    #expect(seen.count == 8)
  }

  @Test func quickStepsAddUp() {
    var motion = start
    motion.step(1)
    motion.advance(1 / 60)
    motion.step(1)
    motion.finish()
    #expect(motion.orbit.side == .frontLeft)
  }

  @Test func wheelsTurnByTheDistanceDriven() {
    let radius: Float = 0.345
    #expect(abs(VehicleModel.wheelAngle(2 * .pi * radius, radius: radius) - 2 * .pi) < 0.0001)
    #expect(VehicleModel.wheelAngle(0, radius: radius) == 0)
  }
}
