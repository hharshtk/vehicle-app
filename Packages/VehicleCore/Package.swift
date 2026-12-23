// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "VehicleCore",
  platforms: [.iOS(.v26), .macOS(.v26)],
  products: [.library(name: "VehicleCore", targets: ["VehicleCore"])],
  targets: [
    .target(name: "VehicleCore"),
    .testTarget(name: "VehicleCoreTests", dependencies: ["VehicleCore"]),
  ],
  swiftLanguageModes: [.v6]
)
