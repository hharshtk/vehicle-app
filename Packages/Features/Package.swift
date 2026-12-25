// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "Features",
  defaultLocalization: "en",
  platforms: [.iOS(.v26)],
  products: [.library(name: "Features", targets: ["Features"])],
  dependencies: [
    .package(path: "../VehicleCore"),
    .package(path: "../VehicleData"),
    .package(path: "../DesignSystem"),
    .package(path: "../Garage3D"),
  ],
  targets: [
    .target(
      name: "Features",
      dependencies: [
        .product(name: "VehicleCore", package: "VehicleCore"),
        // Empty in release builds.
        .product(name: "GarageFixtures", package: "VehicleCore"),
        .product(name: "VehicleData", package: "VehicleData"),
        .product(name: "DesignSystem", package: "DesignSystem"),
        .product(name: "Garage3D", package: "Garage3D"),
      ]
    )
    // Its tests run on a simulator, so they are a target of the Xcode project. See scripts/test-app.sh.
  ],
  swiftLanguageModes: [.v6]
)
