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
        .library(name: "JARVISIdentity", targets: ["JARVISIdentity"]),
        .library(name: "JARVISInference", targets: ["JARVISInference"]),
        .library(name: "JARVISModels", targets: ["JARVISModels"]),
        .library(name: "JARVISChatViews", targets: ["JARVISChatViews"]),
        .library(name: "JARVISVoiceViews", targets: ["JARVISVoiceViews"]),
        .library(name: "JARVISAppIntents", targets: ["JARVISAppIntents"]),
        .library(name: "JARVISWidgets", targets: ["JARVISWidgets"]),
        .library(name: "JARVISLiveActivities", targets: ["JARVISLiveActivities"]),
        .library(name: "JARVISControlCenter", targets: ["JARVISControlCenter"]),
        .library(name: "JARVISShortcuts", targets: ["JARVISShortcuts"]),
        .library(name: "JARVISSettings", targets: ["JARVISSettings"]),
        .library(name: "JARVISData", targets: ["JARVISData"]),
        .library(name: "JARVISVoice", targets: ["JARVISVoice"]),
        .library(name: "JARVISFoundationModels", targets: ["JARVISFoundationModels"]),
    ],
    dependencies: [
        // llama.cpp Swift bindings for local GGUF inference
        .package(path: "./Dependencies/llama.swift"),
        // WhisperKit for on-device STT
        .package(url: "https://github.com/huggingface/WhisperKit", from: "0.1.0"),
        // Kokoro TTS
        .package(url: "https://github.com/hexgrad/kokoro-swift", from: "0.1.0"),
    ],
    targets: [
        .executableTarget(
            name: "JARVISApp",
            dependencies: [
                .product(name: "LlamaSwift", package: "llama.swift"),
                .target(name: "JARVISIdentity"),
                .target(name: "JARVISInference"),
                .target(name: "JARVISModels"),
                .target(name: "JARVISChatViews"),
                .target(name: "JARVISVoiceViews"),
                .target(name: "JARVISAppIntents"),
                .target(name: "JARVISWidgets"),
                .target(name: "JARVISLiveActivities"),
                .target(name: "JARVISControlCenter"),
                .target(name: "JARVISShortcuts"),
                .target(name: "JARVISSettings"),
                .target(name: "JARVISData"),
                .target(name: "JARVISVoice"),
                .target(name: "JARVISFoundationModels"),
            ],
            path: "JARVISApp/Sources",
            exclude: [
                "Views/Chat",
                "Inference",
                "Models",
                "NativeCore",
                "Data",
                "Voice",
                "Identity",
                "Views/Voice",
                "Views/Chat",
                "System",
                "Settings",
                "Voice",
                "Data",
                "Identity",
                "Inference",
                "Models",
                "Views"
            ]
        ),
        
        // Framework Targets
        .target(
            name: "JARVISIdentity",
            dependencies: [],
            path: "JARVISApp/Sources/Identity"
        ),
        .target(
            name: "JARVISInference",
            dependencies: [
                .product(name: "LlamaSwift", package: "llama.swift"),
            ],
            path: "JARVISApp/Sources/Inference"
        ),
        .target(
            name: "JARVISFoundationModels",
            dependencies: [],
            path: "JARVISApp/Sources/Inference/FoundationModels"
        ),
        .target(
            name: "JARVISModels",
            dependencies: [
                "JARVISIdentity",
            ],
            path: "JARVISApp/Sources/Models"
        ),
        .target(
            name: "JARVISChatViews",
            dependencies: [
                "JARVISIdentity",
                "JARVISInference",
                "JARVISModels",
            ],
            path: "JARVISApp/Sources/Views/Chat"
        ),
        .target(
            name: "JARVISVoiceViews",
            dependencies: [
                "JARVISIdentity",
                "JARVISInference",
                "JARVISModels",
            ],
            path: "JARVISApp/Sources/Views/Voice"
        ),
        .target(
            name: "JARVISAppIntents",
            dependencies: [
                "JARVISIdentity",
                "JARVISInference",
                "JARVISModels",
            ],
            path: "JARVISApp/Sources/System/AppIntents"
        ),
        .target(
            name: "JARVISWidgets",
            dependencies: [
                "JARVISIdentity",
                "JARVISInference",
                "JARVISModels",
            ],
            path: "JARVISApp/Sources/System/Widgets"
        ),
        .target(
            name: "JARVISLiveActivities",
            dependencies: [
                "JARVISIdentity",
                "JARVISInference",
            ],
            path: "JARVISApp/Sources/System/LiveActivities"
        ),
        .target(
            name: "JARVISControlCenter",
            dependencies: [
                "JARVISIdentity",
                "JARVISInference",
            ],
            path: "JARVISApp/Sources/System/ControlCenter"
        ),
        .target(
            name: "JARVISShortcuts",
            dependencies: [
                "JARVISIdentity",
                "JARVISInference",
            ],
            path: "JARVISApp/Sources/System/Shortcuts"
        ),
        .target(
            name: "JARVISSettings",
            dependencies: [
                "JARVISIdentity",
                "JARVISInference",
                "JARVISModels",
            ],
            path: "JARVISApp/Sources/Settings"
        ),
        .target(
            name: "JARVISData",
            dependencies: [
                "JARVISIdentity",
            ],
            path: "JARVISApp/Sources/Data"
        ),
        .target(
            name: "JARVISVoice",
            dependencies: [
                .product(name: "WhisperKit", package: "WhisperKit"),
                .product(name: "Kokoro", package: "kokoro-swift"),
            ],
            path: "JARVISApp/Sources/Voice"
        ),
        .target(
            name: "JARVISFoundationModels",
            dependencies: [],
            path: "JARVISApp/Sources/Inference/FoundationModels"
        ),
    ]
)