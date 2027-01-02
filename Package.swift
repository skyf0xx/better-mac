// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MacDesktop",
    platforms: [.macOS("27.0")],
    targets: [
        .target(name: "DeskCore", path: "Sources/Core"),
        .target(name: "DeskRuntime", dependencies: ["DeskCore"], path: "Sources/Runtime"),
        .target(name: "DeskSystem", dependencies: ["DeskCore", "DeskRuntime"], path: "Sources/System"),
        .target(name: "DeskFeatures", dependencies: ["DeskCore", "DeskRuntime", "DeskSystem"], path: "Sources/Features"),
        .executableTarget(name: "Shell", dependencies: ["DeskFeatures", "DeskRuntime"], path: "Sources/ShellApp"),
        .executableTarget(name: "Explorer", dependencies: ["DeskFeatures", "DeskRuntime"], path: "Sources/ExplorerApp"),
        .testTarget(name: "RuntimeTests", dependencies: ["DeskRuntime"]),
        .testTarget(name: "CoreTests", dependencies: ["DeskCore"]),
        .testTarget(name: "SystemTests", dependencies: ["DeskSystem"]),
        .testTarget(name: "FeaturesTests", dependencies: ["DeskFeatures"]),
    ]
)

// A developer tool that releases must not contain. scripts/playground.sh asks for it.
if Context.environment["PREVIEW_PLAYGROUND"] != nil {
    package.targets.append(
        .executableTarget(name: "PreviewPlayground", dependencies: ["DeskFeatures", "DeskCore"], path: "Probes/taskbar/playground")
    )
}
