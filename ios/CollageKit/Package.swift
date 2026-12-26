// swift-tools-version:6.2
// CollageKit: frames, documents, automatic framing, sorting and color, in pure Swift (Foundation only).
import PackageDescription

let package = Package(
    name: "CollageKit",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [.library(name: "CollageKit", targets: ["CollageKit"])],
    targets: [
        .target(name: "CollageKit"),
        .testTarget(name: "CollageKitTests", dependencies: ["CollageKit"]),
    ]
)
