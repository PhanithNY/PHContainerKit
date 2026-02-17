// swift-tools-version: 5.10
import PackageDescription

let package = Package(
  name: "PHContainerKit",
  platforms: [
    .macOS(.v13),
    .iOS(.v13)
  ],
  products: [
    .library(
      name: "PHContainerKit",
      targets: ["PHContainerKit"]
    )
  ],
  targets: [
    .target(
      name: "PHContainerKit"
    ),
    .testTarget(
      name: "PHContainerKitTests",
      dependencies: ["PHContainerKit"]
    )
  ]
)
