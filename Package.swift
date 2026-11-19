// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "ReaderCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "ReaderCore", targets: ["ReaderCore"])],
    dependencies: [.package(path: "Vendor/xn-ptts/ios/PhononTTS")],
    targets: [
        .target(name: "ReaderCore"),
        .testTarget(name: "ReaderCoreTests", dependencies: ["ReaderCore"]),
        .testTarget(name: "PhononPlayerTests", dependencies: [.product(name: "ptts", package: "PhononTTS")])
    ]
)
