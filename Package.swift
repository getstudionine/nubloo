// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Nubloo",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic: where the sun and moon are, the sky's colours, the place and its weather. Foundation only.
        .target(name: "NublooCore"),
        // The app: the wallpaper behind the desktop icons, the widgets on it, the menu.
        .executableTarget(name: "Nubloo", dependencies: ["NublooCore"]),
        // Checks for the core: `swift run NublooChecks`.
        .executableTarget(name: "NublooChecks", dependencies: ["NublooCore"]),
    ]
)
