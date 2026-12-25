import Foundation
import RealityKit
import Testing
import VehicleCore
import simd
@testable import Garage3D

@Suite struct ShapeTests {
  private static let car = VehicleParts.make(.hatchback)

  @Test func theHatchbackHasEveryPartOfTheContract() {
    let parts = Self.car
    let names = Set(parts.surfaces.keys).union(parts.wheels.keys).union(parts.plates.keys)
    #expect(names.isSuperset(of: PartName.required(for: .hatchback)))
    #expect(parts.surfaces[.body]?[.paint] != nil)
  }

  /// Lines are cut into the surface, so nothing between them may go missing or tear.
  @Test func lampsAndIntakeAreWhole() {
    let lens = Self.car.surfaces[.headlights]!.values.flatMap(\.positions)
    #expect(lens.map(\.x).max()! > 0.70 && lens.map(\.x).min()! < -0.70)
    #expect(Set(Self.car.surfaces[.glass]![.glass]!.positions.map { $0.x > 0 }).count == 2)
  }

  @Test func itStaysWithinTheTriangleLimit() {
    let count = Self.car.triangleCount
    #expect(count <= 60_000, "\(count) triangles")
  }

  @Test func itStandsOnTheGroundInTheMiddle() {
    let tyres = Self.car.wheels.values.flatMap { wheel in (wheel.surfaces[.rubber]?.positions ?? []).map { $0 + wheel.axle } }
    #expect(abs(tyres.map(\.y).min()! ) < 0.002)
    let paint = Self.car.surfaces[.body]![.paint]!.positions
    #expect(paint.allSatisfy { $0.y > 0.1 })
    #expect(abs(paint.map(\.x).max()! + paint.map(\.x).min()!) < 0.02)
    #expect(abs(paint.map(\.z).max()! + paint.map(\.z).min()!) < 0.2)
  }

  /// A triangle that faces inwards is invisible, which leaves a hole.
  @Test func everySurfaceFacesOut() {
    let car = Self.car
    let all = car.surfaces.values.flatMap { $0 } + car.wheels.values.flatMap { $0.surfaces.map { $0 } }
    for (finish, mesh) in all where finish != .gap {
      var wrong = 0
      for start in stride(from: 0, to: mesh.triangles.count, by: 3) {
        let index = (0..<3).map { Int(mesh.triangles[start + $0]) }
        let points = index.map { mesh.positions[$0] }
        let face = cross(points[1] - points[0], points[2] - points[0])
        let normal = index.reduce(Point3.zero) { $0 + mesh.normals[$1] }
        if length(face) > 1e-7, dot(normalize(face), normalize(normal)) < 0 { wrong += 1 }
      }
      #expect(Double(wrong) <= Double(mesh.triangleCount) * 0.004, "\(finish): \(wrong) of \(mesh.triangleCount)")
      #expect(mesh.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
      #expect(mesh.normals.allSatisfy { abs(length($0) - 1) < 0.01 })
    }
  }

  @Test func cuttingLosesNothing() {
    let ball = Mesh.ball(.zero, [1, 1, 1], rows: 30, columns: 60)
    func area(_ mesh: Mesh) -> Float {
      stride(from: 0, to: mesh.triangles.count, by: 3).reduce(0) { sum, start in
        let points = mesh.triangles[start...start + 2].map { mesh.positions[Int($0)] }
        return sum + length(cross(points[1] - points[0], points[2] - points[0])) / 2
      }
    }
    let cut = ball.cut { $0.y - 0.3 }
    #expect(abs(area(cut.inside) + area(cut.outside) - area(ball)) < 0.001)
    #expect(cut.inside.positions.allSatisfy { $0.y < 0.301 })
    #expect(cut.outside.positions.allSatisfy { $0.y > 0.299 })
    #expect(cut.rim.allSatisfy { abs($0.from.y - 0.3) < 0.001 })
  }

  @Test func platesFaceForwardAndBack() throws {
    let front = try #require(Self.car.plates[.frontPlate])
    let rear = try #require(Self.car.plates[.rearPlate])
    #expect(front.facing.z > 0.9 && front.center.z > 1.5)
    #expect(rear.facing.z < -0.9 && rear.center.z < -1.5)
    // Text runs from left to right for someone in front of the plate.
    #expect(front.right.x > 0.9)
    #expect(rear.right.x < -0.9)
  }

  /// The model goes to a file and comes back, the way an artist's model would.
  @MainActor @Test func aFileWithTheSameNamesCanReplaceIt() async throws {
    let built = try await VehicleModel.load(.hatchback)
    let file = FileManager.default.temporaryDirectory.appending(path: "Car-\(UUID()).reality")
    defer { try? FileManager.default.removeItem(at: file) }
    try await built.root.write(to: file)
    let loaded = try await VehicleModel(.hatchback, contentsOf: file)
    #expect(loaded.wheelPlaces.count == 4)
    #expect(Set(loaded.plates.keys) == [.frontPlate, .rearPlate])
    #expect(distance(loaded.size, built.size) < 0.05)
    loaded.paint(.init(red: 0, green: 0, blue: 1))
    try loaded.setPlates("ABC 123")
  }

  @MainActor @Test func aFileWithoutTheNamesIsRefused() async throws {
    let file = FileManager.default.temporaryDirectory.appending(path: "Box-\(UUID()).reality")
    defer { try? FileManager.default.removeItem(at: file) }
    try await Entity(components: ModelComponent(mesh: .generateBox(size: 1), materials: [SimpleMaterial()])).write(to: file)
    await #expect(throws: (any Error).self) { try await VehicleModel(.hatchback, contentsOf: file) }
  }

  @Test(arguments: BodyType.allCases) func everyBodyTypeHasAModel(type: BodyType) {
    let parts = VehicleParts.make(type)
    let names = Set(parts.surfaces.keys).union(parts.wheels.keys).union(parts.plates.keys)
    #expect(names.isSuperset(of: PartName.required(for: type)))
    #expect(parts.triangleCount <= 60_000, "\(parts.triangleCount) triangles")
    // Both plates, so the number shows from the front and the back.
    #expect(Set(parts.plates.keys) == [.frontPlate, .rearPlate])
  }
}
