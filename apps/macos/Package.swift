// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RememberThis",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        // Used by the iOS app.
        .library(name: "RememberThisClient", targets: ["RememberThisClient"]),
        .library(name: "RememberThisDesign", targets: ["RememberThisDesign"]),
        .executable(name: "RememberThis", targets: ["RememberThis"]),
        .executable(name: "RememberThisUnitTests", targets: ["RememberThisUnitTests"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-protobuf.git", from: "1.38.1")
    ],
    targets: [
        .target(name: "RememberThisCore"),
        .target(name: "RememberThisDesign"),
        .target(
            name: "RememberThisProtocol",
            dependencies: [.product(name: "SwiftProtobuf", package: "swift-protobuf")]
        ),
        .target(
            name: "RememberThisClient",
            dependencies: ["RememberThisProtocol", .product(name: "SwiftProtobuf", package: "swift-protobuf")]
        ),
        .executableTarget(name: "RememberThis", dependencies: ["RememberThisCore", "RememberThisDesign", "RememberThisProtocol"]),
        .executableTarget(
            name: "RememberThisUnitTests",
            dependencies: ["RememberThisCore", "RememberThisDesign"],
            path: "Tests/RememberThisTests"
        ),
        .testTarget(name: "RememberThisCoreTests", dependencies: ["RememberThisCore"]),
        .testTarget(name: "RememberThisClientTests", dependencies: ["RememberThisClient", "RememberThisProtocol", "RememberThis"])
    ]
)
