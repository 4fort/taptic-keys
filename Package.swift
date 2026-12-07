// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TapticKeys",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "TapticKeys", targets: ["TapticKeys"])
    ],
    targets: [
        .executableTarget(
            name: "TapticKeys",
            path: "Sources/TapticKeys",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("CoreFoundation"),
                .linkedFramework("SwiftUI")
            ]
        )
    ]
)
