import Foundation

/// Inference settings for model configuration
@MainActor
final class InferenceSettings: ObservableObject {
    static let shared = InferenceSettings()

    @Published var contextLength: Int = 4096 {
        didSet { save() }
    }

    @Published var temperature: Double = 0.7 {
        didSet { save() }
    }

    @Published var topP: Double = 0.9 {
        didSet { save() }
    }

    @Published var topK: Int = 40 {
        didSet { save() }
    }

    @Published var repeatPenalty: Double = 1.1 {
        didSet { save() }
    }

    @Published var maxTokens: Int = 2048 {
        didSet { save() }
    }

    @Published var useMMap: Bool = true {
        didSet { save() }
    }

    @Published var useMLock: Bool = false {
        didSet { save() }
    }

    @Published var gpuLayers: Int = -1 {
        didSet { save() }
    }

    @Published var threads: Int = 0 {
        didSet { save() }
    }

    let contextOptions: [Int] = [2048, 4096, 8192, 16384, 32768]

    private let userDefaults = UserDefaults.standard
    private let settingsKey = "InferenceSettings"

    private init() {
        load()
    }

    private func load() {
        if let data = userDefaults.data(forKey: settingsKey),
           let settings = try? JSONDecoder().decode(SettingsData.self, from: data) {
            apply(settings)
        }
    }

    private func save() {
        let data = SettingsData(
            contextLength: contextLength,
            temperature: temperature,
            topP: topP,
            topK: topK,
            repeatPenalty: repeatPenalty,
            maxTokens: maxTokens,
            useMMap: useMMap,
            useMLock: useMLock,
            gpuLayers: gpuLayers,
            threads: threads
        )
        if let encoded = try? JSONEncoder().encode(data) {
            userDefaults.set(encoded, forKey: settingsKey)
        }
    }

    private func apply(_ settings: SettingsData) {
        contextLength = settings.contextLength
        temperature = settings.temperature
        topP = settings.topP
        topK = settings.topK
        repeatPenalty = settings.repeatPenalty
        maxTokens = settings.maxTokens
        useMMap = settings.useMMap
        useMLock = settings.useMLock
        gpuLayers = settings.gpuLayers
        threads = settings.threads
    }

    func reset() {
        contextLength = 4096
        temperature = 0.7
        topP = 0.9
        topK = 40
        repeatPenalty = 1.1
        maxTokens = 2048
        useMMap = true
        useMLock = false
        gpuLayers = -1
        threads = 0
    }
}

struct SettingsData: Codable {
    let contextLength: Int
    let temperature: Double
    let topP: Double
    let topK: Int
    let repeatPenalty: Double
    let maxTokens: Int
    let useMMap: Bool
    let useMLock: Bool
    let gpuLayers: Int
    let threads: Int
}