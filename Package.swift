// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JARVISApp",
    platforms: [
        SupportedPlatform.macOS(SupportedPlatform.MacOSVersion.v13_3),
        SupportedPlatform.iOS(SupportedPlatform.iOSVersion.v15)
    ],
    products: [
        .library(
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
    ]
)
