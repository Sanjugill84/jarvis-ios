// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JARVISApp",
    platforms: [
        .macOS("14.0"),
        .iOS("17.0")
    ],
    products: [
        .executable(
            name: "JARVISApp",
            targets: ["JARVISApp"]),
    ],
    dependencies: [
        // llama.cpp Swift bindings for local GGUF inference
        .package(path: "./Dependencies/llama.swift"),
    ],
    targets: [
        .executableTarget(
            name: "JARVISApp",
            dependencies: [
                .product(name: "LlamaSwift", package: "llama.swift"),
            ],
            path: "JARVISApp/Sources"
        ),
        .testTarget(
            name: "JARVISAppTests",
            dependencies: ["JARVISApp"],
            path: "JARVISApp/Tests"
        ),
    ]
)
