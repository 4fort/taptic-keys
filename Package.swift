// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TapticKeys",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "TapticKeys", targets: ["TapticKeys"]),
        .executable(name: "TapticKeysSettings", targets: ["TapticKeysSettings"])
    ],
    targets: [
        .target(
            name: "TapticKeysCore",
            path: "Sources/TapticKeysCore",
            linkerSettings: [
                .linkedFramework("CoreFoundation")
            ]
        ),
        .executableTarget(
            name: "TapticKeys",
            dependencies: ["TapticKeysCore"],
            path: "Sources/TapticKeys",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("CoreFoundation"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .executableTarget(
            name: "TapticKeysSettings",
            dependencies: ["TapticKeysCore"],
            path: "Sources/TapticKeysSettings",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI")
            ]
        )
    ]
)
