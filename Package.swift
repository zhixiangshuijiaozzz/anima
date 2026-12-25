// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Anima",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Anima", targets: ["Anima"])
    ],
    targets: [
        .executableTarget(
            name: "Anima",
            path: "Sources/Anima"
        )
    ]
)
