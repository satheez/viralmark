// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Viralmark",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Viralmark", targets: ["Viralmark"]),
        .executable(name: "ViralmarkInput", targets: ["ViralmarkInput"]),
    ],
    targets: [
        // Pure Foundation logic: word lists, Tamil phonetic typing, autocorrect, learning, settings.
        // Unit-tested; has no macOS-only code.
        .target(name: "ViralmarkCore", path: "Sources/ViralmarkCore"),
        // The input method (a background app macOS loads from ~/Library/Input Methods).
        .executableTarget(
            name: "ViralmarkInput",
            dependencies: ["ViralmarkCore"],
            path: "Sources/ViralmarkInput",
            linkerSettings: [.linkedFramework("InputMethodKit"), .linkedFramework("Carbon")]
        ),
        // The app you open: installs the input method, settings, a place to try it.
        .executableTarget(
            name: "Viralmark",
            dependencies: ["ViralmarkCore"],
            path: "Sources/Viralmark",
            linkerSettings: [.linkedFramework("Carbon")]
        ),
        .testTarget(
            name: "ViralmarkCoreTests",
            dependencies: ["ViralmarkCore"],
            path: "Tests/ViralmarkCoreTests"
        ),
    ]
)
