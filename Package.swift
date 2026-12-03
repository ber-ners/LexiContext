// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "LexiContextCore",
  platforms: [
    .macOS(.v14)
  ],
  products: [
    .library(
      name: "LexiContextCore",
      targets: ["LexiContextCore"]
    )
  ],
  targets: [
    .target(
      name: "LexiContextCore",
      path: "Maccy/LearningCore",
      linkerSettings: [
        .linkedLibrary("sqlite3")
      ]
    ),
    .testTarget(
      name: "LexiContextCoreTests",
      dependencies: ["LexiContextCore"]
    )
  ],
  swiftLanguageModes: [.v6]
)
