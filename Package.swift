// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GoodnotesReader",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "GoodnotesReader",
            path: "Sources/GoodnotesReader",
            linkerSettings: [.linkedLibrary("sqlite3")]
        )
    ],
    swiftLanguageModes: [.v5]
)
