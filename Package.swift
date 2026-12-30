// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Drift",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic: where the sun and moon are, the sky's colours, the place and its weather. Foundation only.
        .target(name: "DriftCore"),
        // The app: the wallpaper behind the desktop icons, the widgets on it, the menu.
        .executableTarget(name: "Drift", dependencies: ["DriftCore"]),
        // Checks for the core: `swift run DriftChecks`.
        .executableTarget(name: "DriftChecks", dependencies: ["DriftCore"]),
    ]
)
