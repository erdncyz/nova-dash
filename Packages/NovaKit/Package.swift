// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "NovaKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "NovaCore", targets: ["NovaCore"]),
        .library(name: "NovaArt", targets: ["NovaArt"]),
        .library(name: "Nova3D", targets: ["Nova3D"]),
    ],
    targets: [
        // Pure game rules: courses, physics, items, bots. No UI imports.
        .target(name: "NovaCore"),
        // Core Graphics artwork shared by the game, the menus and the icon generator.
        .target(name: "NovaArt", dependencies: ["NovaCore"]),
        // Sculpted 3D animals, scenery and course geometry (SceneKit).
        // Optimised in debug builds too: sculpting is far too slow otherwise.
        .target(name: "Nova3D", dependencies: ["NovaCore", "NovaArt"], swiftSettings: [.unsafeFlags(["-O"], .when(configuration: .debug))]),
        // Developer tool: bakes the 3D models, portraits, previews and the app icon.
        .executableTarget(name: "artgen", dependencies: ["NovaArt", "Nova3D"]),
        .testTarget(name: "NovaCoreTests", dependencies: ["NovaCore"], resources: [.copy("Resources/golden.json")]),
    ]
)
