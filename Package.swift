// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "EyeBreak",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "EyeBreak", targets: ["EyeBreak"])
    ],
    targets: [
        .executableTarget(
            name: "EyeBreak",
            path: "Sources/EyeBreak",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Charts"),
                .linkedFramework("Network"),
                .linkedFramework("CryptoKit"),
                .linkedFramework("CoreImage"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        )
    ]
)
