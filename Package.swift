// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LMB",
    platforms: [.macOS("26.4")],
    products: [
        .executable(name: "lmbd", targets: ["lmbd"]),
        .executable(name: "lmbctl", targets: ["lmbctl"]),
        .executable(name: "LMB", targets: ["LMBApp"]),
    ],
    targets: [
        .target(name: "SMCKit", linkerSettings: [.linkedFramework("IOKit")]),
        .target(name: "LMBCore", linkerSettings: [.linkedFramework("IOKit")]),
        .target(
            name: "LMBDaemonKit",
            dependencies: ["SMCKit", "LMBCore"],
            linkerSettings: [.linkedLibrary("sqlite3"), .linkedFramework("IOKit")]
        ),
        .executableTarget(name: "lmbd", dependencies: ["LMBDaemonKit"]),
        .executableTarget(name: "lmbctl", dependencies: ["LMBDaemonKit", "LMBCore"]),
        .executableTarget(
            name: "LMBApp",
            dependencies: ["LMBCore"],
            linkerSettings: [.linkedFramework("ServiceManagement")]
        ),
        .testTarget(name: "LMBCoreTests", dependencies: ["LMBCore"]),
    ]
)
