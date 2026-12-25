// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "VehicleData",
  platforms: [.iOS(.v26), .macOS(.v26)],
  products: [.library(name: "VehicleData", targets: ["VehicleData"])],
  dependencies: [
    .package(path: "../VehicleCore"),
    .package(url: "https://github.com/pointfreeco/sqlite-data", exact: "1.13.0"),
  ],
  targets: [
    .target(
      name: "VehicleData",
      dependencies: [
        .product(name: "VehicleCore", package: "VehicleCore"),
        .product(name: "SQLiteData", package: "sqlite-data"),
      ]
    ),
    .testTarget(
      name: "VehicleDataTests", dependencies: ["VehicleData", .product(name: "GarageFixtures", package: "VehicleCore")],
      resources: [.copy("Fixtures")]
    ),
  ],
  swiftLanguageModes: [.v6]
)
