import CoreGraphics
import DesignSystem
import Foundation
import ImageIO
import Metal
import Testing
import VehicleCore
import UniformTypeIdentifiers
@testable import Garage3D

/// A finished picture of the stage, to look at or to check.
struct Picture {
  let width: Int
  let height: Int
  /// Red, green, blue, alpha for each pixel.
  let bytes: [UInt8]

  @MainActor
  static func of(_ scene: Studio.Scene, width: Int = 1179, height: Int = 900, times: Int = 4) async throws -> Picture {
    let studio = Studio.shared
    let isReady = await studio.prepare(scene.look.type)
    try #require(isReady)
    let device = try #require(studio.device)
    let description = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: width, height: height, mipmapped: false)
    description.usage = [.renderTarget, .shaderRead]
    description.storageMode = .shared
    let texture = try #require(device.makeTexture(descriptor: description))
    // Textures and shaders arrive over the first few pictures.
    for _ in 0..<times {
      await withCheckedContinuation { done in
        do { try studio.draw(scene, into: texture, after: 1 / 60) { done.resume() } } catch { done.resume() }
      }
    }
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    texture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
    return Picture(width: width, height: height, bytes: bytes)
  }

  /// `RENDER_TO=folder swift test` keeps the pictures.
  func keep(_ name: String, on background: CGColor = CGColor(gray: 0.62, alpha: 1)) throws {
    guard let folder = ProcessInfo.processInfo.environment["RENDER_TO"] else { return }
    var bytes = bytes
    let image = bytes.withUnsafeMutableBytes { buffer in
      CGContext(
        data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
    }
    let canvas = CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let area = CGRect(x: 0, y: 0, width: width, height: height)
    canvas.setFillColor(background)
    canvas.fill(area)
    canvas.draw(try #require(image), in: area)
    let file = URL(filePath: folder).appending(path: "\(name).png")
    let destination = try #require(CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, canvas.makeImage()!, nil)
    CGImageDestinationFinalize(destination)
  }
}

extension Picture {
  /// The share of pixels that pass.
  func share(_ passes: (_ red: Int, _ green: Int, _ blue: Int, _ alpha: Int) -> Bool) -> Double {
    var count = 0
    for start in stride(from: 0, to: bytes.count, by: 4)
    where passes(Int(bytes[start]), Int(bytes[start + 1]), Int(bytes[start + 2]), Int(bytes[start + 3])) { count += 1 }
    return Double(count) / Double(width * height)
  }

  /// The share of pixels that clearly differ.
  func difference(from other: Picture) -> Double {
    var count = 0
    for start in stride(from: 0, to: bytes.count, by: 4)
    where (0..<4).contains(where: { abs(Int(bytes[start + $0]) - Int(other.bytes[start + $0])) > 24 }) { count += 1 }
    return Double(count) / Double(width * height)
  }
}

/// Real pictures from the real renderer. They share one studio, so they run one after the other.
@MainActor
@Suite(.serialized)
struct RenderTests {
  private func look(_ paint: String = "#C8102E", plate: String = "") -> VehicleLook {
    VehicleLook(type: .hatchback, paint: RGB(hex: paint)!, plate: plate)
  }

  private func small(_ scene: Studio.Scene) async throws -> Picture { try await .of(scene, width: 590, height: 450) }

  @Test func theStudioIsSeeThroughAroundTheVehicle() async throws {
    let picture = try await small(.init(look: look()))
    #expect(picture.bytes[3] == 0, "The top left corner is empty")
    #expect((0.15...0.7).contains(picture.share { _, _, _, alpha in alpha == 255 }))
  }

  @Test func thePaintIsTheOwners() async throws {
    let red = try await small(.init(look: look("#C8102E")))
    #expect(red.share { red, green, blue, _ in red > 110 && red > green * 2 && red > blue * 2 } > 0.08)
    let blue = try await small(.init(look: look("#2563C9")))
    #expect(blue.share { red, green, blue, _ in blue > 110 && blue > red * 2 } > 0.08)
    #expect(blue.share { red, green, blue, _ in red > 110 && red > green * 2 && red > blue * 2 } < 0.005)
  }

  @Test(arguments: [("front", Float(0)), ("rear", Float.pi)]) func thePlateShowsTheRegistration(name: String, yaw: Float) async throws {
    let orbit = Orbit(yaw: yaw, pitch: 0.12, zoom: 1.6)
    let blank = try await small(.init(look: look(), orbit: orbit))
    let filled = try await small(.init(look: look(plate: "KA 01 AB 1234"), orbit: orbit))
    let other = try await small(.init(look: look(plate: "東京 330 あ"), orbit: orbit))
    #expect(filled.difference(from: blank) > 0.002)
    #expect(other.difference(from: filled) > 0.002)
    try filled.keep("plate-\(name)")
    try other.keep("plate-\(name)-other")
  }

  @Test func headlightsAndWheelsAnswer() async throws {
    let still = try await small(.init(look: look()))
    #expect(try await small(.init(look: look(), headlights: 1)).difference(from: still) > 0.0005)
    #expect(try await small(.init(look: look(), distance: -0.4)).difference(from: still) > 0.05)
    #expect(try await small(.init(look: look())).difference(from: still) < 0.0005, "The same scene gives the same picture")
  }

  /// Models take turns on one stage, so the pages of a swipe can each draw their own.
  @Test func aVehicleThatComesBackOnStageIsDrawnAtOnceAsBefore() async throws {
    let car = Studio.Scene(look: look(plate: "KA 01 AB 1234"))
    let scooter = Studio.Scene(look: VehicleLook(type: .scooter, paint: Paint.gray.rgb))
    let before = try await small(car)
    let between = try await small(scooter)
    let after = try await Picture.of(car, width: 590, height: 450, times: 1)
    #expect(between.difference(from: before) > 0.05, "The two can be told apart")
    #expect(after.difference(from: before) < 0.0005)
  }

  /// For the eye: `RENDER_TO=folder swift test --filter gallery` keeps every angle and colour.
  @Test(.enabled(if: ProcessInfo.processInfo.environment["RENDER_TO"] != nil)) func gallery() async throws {
    for (name, orbit) in [
      ("hero", Orbit.hero), ("front", Orbit(yaw: 0, pitch: 0.1, zoom: 1)), ("side", Orbit(yaw: .pi / 2, pitch: 0.05, zoom: 1)),
      ("rear", Orbit(yaw: .pi + 0.6, pitch: 0.2, zoom: 1)), ("top", Orbit(yaw: -0.6, pitch: 1.05, zoom: 1)),
      ("low", Orbit(yaw: 0.9, pitch: 0.035, zoom: 1.5)), ("back", Orbit(yaw: .pi, pitch: 0.12, zoom: 1.6)),
      ("glass", Orbit(yaw: 2.0, pitch: 0.2, zoom: 1.8)), ("close", Orbit(yaw: -0.62, pitch: 0.16, zoom: 2.4)),
    ] {
      try await Picture.of(.init(look: look(plate: "KA 01 AB 1234"), orbit: orbit, headlights: name == "close" ? 1 : 0)).keep(name)
    }
    for type in BodyType.allCases {
      print(type.rawValue, VehicleParts.make(type).triangleCount, "triangles")
      for (name, orbit) in [
        ("hero", Orbit.hero), ("side", Orbit(yaw: .pi / 2, pitch: 0.05, zoom: 1)), ("rear", Orbit(yaw: .pi + 0.6, pitch: 0.25, zoom: 1)),
      ] {
        let look = VehicleLook(type: type, paint: RGB(hex: "#C8102E")!, plate: "KA 01 AB 1234")
        try await Picture.of(.init(look: look, orbit: orbit), width: 786, height: 600).keep("\(type.rawValue)-\(name)")
      }
    }
    for paint in Paint.allCases {
      try await Picture.of(.init(look: look(paint.rgb.hex, plate: "KA 01 AB 1234")), width: 786, height: 600).keep("paint-\(paint.rawValue)")
    }
  }
}

extension RenderTests {
  @Test(arguments: BodyType.allCases) func theSidePictureEndsWhereTheVehicleDoes(_ type: BodyType) async throws {
    let image = try #require(await VehiclePicture.side(type, paint: Paint.red.rgb))
    #expect((1.2...4).contains(Double(image.width) / Double(image.height)), "\(type) is longer than it is high")
    #expect(image.width > 200)
    let again = await VehiclePicture.side(type, paint: Paint.red.rgb)
    #expect(again === image, "Drawn once and kept")
    guard let folder = ProcessInfo.processInfo.environment["RENDER_TO"] else { return }
    let file = URL(filePath: folder).appending(path: "road-\(type.rawValue).png")
    let destination = try #require(CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
  }
}
