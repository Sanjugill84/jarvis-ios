// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JARVISApp",
    platforms: [
        .iOS(.v15)
    ],
    products: [
        .library(
            name: "JARVISApp",
            targets: ["JARVISApp"]),
    ],
    dependencies: [
        // llama.cpp Swift bindings for local GGUF inference
        .package(url: "https://github.com/ggml-org/llama.swift.git", from: "0.5.0"),
    ],
    targets: [
        .target(
            name: "JARVISApp",
            dependencies: [
                .product(name: "llama", package: "llama.swift"),
            ],
            path: "JARVISApp/Sources"),
    ]
)
