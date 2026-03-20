// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "EnvVault",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "EnvVaultCore", targets: ["EnvVaultCore"]),
        .executable(name: "envvault", targets: ["EnvVault"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.3.0"),
    ],
    targets: [
        .target(
            name: "EnvVaultCore",
            path: "Sources/EnvVaultCore"
        ),
        .executableTarget(
            name: "EnvVault",
            dependencies: [
                "EnvVaultCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            path: "Sources/EnvVault"
        ),
        .executableTarget(
            name: "EnvVaultApp",
            dependencies: ["EnvVaultCore"],
            path: "Sources/EnvVaultApp"
        ),
        .testTarget(
            name: "EnvVaultCoreTests",
            dependencies: ["EnvVaultCore"],
            path: "Tests/EnvVaultCoreTests"
        ),
    ]
)
