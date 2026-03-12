// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "EnvVault",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "EnvVault",
            path: "Sources/EnvVault"
        )
    ]
)
