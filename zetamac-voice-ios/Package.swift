// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ArithmeticCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "ArithmeticCore", targets: ["ArithmeticCore"])],
    targets: [
        .target(name: "ArithmeticCore", path: "Core"),
        .testTarget(name: "ArithmeticCoreTests", dependencies: ["ArithmeticCore"], path: "CoreTests")
    ]
)
