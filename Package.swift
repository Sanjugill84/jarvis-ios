// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JARVISApp",
    platforms: [
        .macOS("13.3"),
        .iOS("17.0")
    ],
    products: [
        .library(
            name: "JARVISApp",
            targets: ["JARVISApp"]),
    ],
    dependencies: [],
    targets: [
        .target(
            name: "JARVISApp",
            dependencies: [],
            path: "JARVISApp/Sources"
        ),
    ]
)
