// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "Features",
  defaultLocalization: "en",
  platforms: [.iOS(.v26), .macOS(.v26)],
  products: [.library(name: "Features", targets: ["Features"])],
  dependencies: [
    .package(path: "../VehicleCore"),
    .package(path: "../VehicleData"),
    .package(path: "../DesignSystem"),
  ],
  targets: [
    .target(
      name: "Features",
      dependencies: [
        .product(name: "VehicleCore", package: "VehicleCore"),
        .product(name: "VehicleData", package: "VehicleData"),
        .product(name: "DesignSystem", package: "DesignSystem"),
      ]
    )
  ],
  swiftLanguageModes: [.v6]
)
