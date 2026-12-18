// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "LyricsOverlay",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "LyricsOverlay",
            path: "Sources/LyricsOverlay"
        )
    ]
)
