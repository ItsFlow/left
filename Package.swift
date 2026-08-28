// swift-tools-version: 6.0

import PackageDescription

let package = Package(
  name: "Left",
  platforms: [
    .macOS(.v13)
  ],
  products: [
    .library(name: "LeftCore", targets: ["LeftCore"]),
    .executable(name: "Left", targets: ["Left"]),
  ],
  targets: [
    .target(name: "LeftCore"),
    .executableTarget(
      name: "Left",
      dependencies: ["LeftCore"]
    ),
    .testTarget(
      name: "LeftCoreTests",
      dependencies: ["LeftCore"]
    ),
  ]
)
