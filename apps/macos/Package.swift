// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RememberThis",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "RememberThis", targets: ["RememberThis"]),
        .executable(name: "RememberThisUnitTests", targets: ["RememberThisUnitTests"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-protobuf.git", from: "1.38.1")
    ],
    targets: [
        .target(name: "RememberThisCore"),
        .target(
            name: "RememberThisProtocol",
            dependencies: [.product(name: "SwiftProtobuf", package: "swift-protobuf")]
        ),
        .executableTarget(name: "RememberThis", dependencies: ["RememberThisCore", "RememberThisProtocol"]),
        .executableTarget(
            name: "RememberThisUnitTests",
            dependencies: ["RememberThisCore"],
            path: "Tests/RememberThisTests"
        ),
        .testTarget(name: "RememberThisCoreTests", dependencies: ["RememberThisCore"])
    ]
)
