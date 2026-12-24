// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "Garage3D",
  defaultLocalization: "en",
  platforms: [.iOS(.v26), .macOS(.v26)],
  products: [.library(name: "Garage3D", targets: ["Garage3D"])],
  dependencies: [
    .package(path: "../VehicleCore"),
    .package(path: "../DesignSystem"),
  ],
  targets: [
    .target(
      name: "Garage3D",
      dependencies: [
        .product(name: "VehicleCore", package: "VehicleCore"),
        .product(name: "DesignSystem", package: "DesignSystem"),
      ],
      // Shapes are calculated on the device. Without this, a debug build needs seconds for what should take a blink.
      swiftSettings: [.unsafeFlags(["-O"], .when(configuration: .debug))]
    ),
    .testTarget(name: "Garage3DTests", dependencies: ["Garage3D"]),
  ],
  swiftLanguageModes: [.v6]
)
