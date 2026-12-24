// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "JARVISApp",
    platforms: [
        .iOS(.v26)
    ],
    products: [
        .library(
            name: "JARVISApp",
            targets: ["JARVISApp"]),
    ],
    dependencies: [
        // llama.cpp Swift bindings for local GGUF inference
        .package(url: "https://github.com/ggml-org/llama.swift.git", from: 0.1.0),
    ],
    targets: [
        .target(
            name: "JARVISApp",
            dependencies: [
                .product(name: "llama", package: "llama.swift"),
            ],
            path: "JARVISApp/Sources"),
        .testTarget(
            name: "JARVISTests",
            dependencies: ["JARVISApp"],
            path: "JARVISApp/Tests"),
    ]
)
