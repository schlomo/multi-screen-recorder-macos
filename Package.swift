// swift-tools-version: 6.3

import PackageDescription

let strictSettings: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .treatAllWarnings(as: .error),
]

let package = Package(
    name: "MultiScreenRecorder",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.8.2"),
    ],
    targets: [
        // The median every target shares (a calibration, the end-to-end tests' truth).
        .target(
            name: "Statistics",
            swiftSettings: strictSettings
        ),
        .target(
            name: "RecorderLogic",
            dependencies: ["Statistics"],
            swiftSettings: strictSettings
        ),
        .target(
            name: "RecorderCore",
            dependencies: ["RecorderLogic", "Statistics"],
            swiftSettings: strictSettings
        ),
        .executableTarget(
            name: "msr",
            dependencies: [
                "RecorderLogic",
                "RecorderCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            swiftSettings: strictSettings
        ),
        // The end-to-end tests (docs/design/end-to-end-tests.md): test
        // equipment, never in the app bundle.
        .target(
            name: "VirtualScreen",
            cSettings: [.unsafeFlags(["-Werror"])]
        ),
        .target(
            name: "EndToEndLogic",
            dependencies: ["Statistics"],
            swiftSettings: strictSettings
        ),
        // The test camera, a camera extension the VM's image installs (scripts/build-test-camera).
        .executableTarget(
            name: "TestCamera",
            dependencies: ["EndToEndLogic"],
            swiftSettings: strictSettings
        ),
        .executableTarget(
            name: "msr-end-to-end",
            dependencies: [
                "EndToEndLogic",
                "Statistics",
                "VirtualScreen",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "StatisticsTests",
            dependencies: ["Statistics"],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "RecorderLogicTests",
            dependencies: ["RecorderLogic", "Statistics"],
            exclude: ["Fixtures"],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "RecorderCoreTests",
            dependencies: ["RecorderCore", "RecorderLogic"],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "AppTests",
            dependencies: ["msr", "RecorderCore", "RecorderLogic"],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "EndToEndLogicTests",
            dependencies: ["EndToEndLogic"],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "CommandTests",
            dependencies: ["msr", "msr-end-to-end"],
            swiftSettings: strictSettings
        ),
    ]
)
