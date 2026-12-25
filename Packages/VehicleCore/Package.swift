// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "VehicleCore",
  platforms: [.iOS(.v26), .macOS(.v26)],
  products: [
    .library(name: "VehicleCore", targets: ["VehicleCore"]),
    // Made-up garages for development and tests. Every file is inside `#if DEBUG`, so a release build gets an empty module.
    .library(name: "GarageFixtures", targets: ["GarageFixtures"]),
  ],
  targets: [
    .target(name: "VehicleCore"),
    .target(name: "GarageFixtures", dependencies: ["VehicleCore"]),
    .testTarget(name: "VehicleCoreTests", dependencies: ["VehicleCore"]),
    .testTarget(name: "GarageFixturesTests", dependencies: ["GarageFixtures", "VehicleCore"]),
  ],
  swiftLanguageModes: [.v6]
)
