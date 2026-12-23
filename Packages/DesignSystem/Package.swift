// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "DesignSystem",
  defaultLocalization: "en",
  platforms: [.iOS(.v26), .macOS(.v26)],
  products: [.library(name: "DesignSystem", targets: ["DesignSystem"])],
  dependencies: [.package(path: "../VehicleCore")],
  targets: [
    .target(
      name: "DesignSystem",
      dependencies: [.product(name: "VehicleCore", package: "VehicleCore")],
      resources: [.process("Resources")]
    ),
    .testTarget(name: "DesignSystemTests", dependencies: ["DesignSystem"]),
  ],
  swiftLanguageModes: [.v6]
)
