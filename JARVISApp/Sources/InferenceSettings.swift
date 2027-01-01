import Foundation
import Combine

/// Persisted sampling and prompt settings shared by the inference stack and Settings UI.
@MainActor
final class InferenceSettings: ObservableObject {
    static let shared = InferenceSettings()

    nonisolated static let defaultSystemPrompt = "You are JARVIS, a sharp, helpful on-device AI assistant. Be accurate, concise, and honest when you are unsure."

    private enum Keys {
        static let systemPrompt = "jarvis.settings.systemPrompt"
        static let temperature = "jarvis.settings.temperature"
        static let topP = "jarvis.settings.topP"
        static let topK = "jarvis.settings.topK"
        static let minP = "jarvis.settings.minP"
        static let repeatPenalty = "jarvis.settings.repeatPenalty"
        static let maxTokens = "jarvis.settings.maxTokens"
        static let contextLength = "jarvis.settings.contextLength"
        static let enableThinking = "jarvis.settings.enableThinking"
        static let autoLoadOnLaunch = "jarvis.settings.autoLoadOnLaunch"
        static let inferenceBackend = "jarvis.settings.inferenceBackend"
    }

    let contextOptions = [2048, 4096, 8192]

    @Published var systemPrompt: String { didSet { defaults.set(systemPrompt, forKey: Keys.systemPrompt) } }
    @Published var temperature: Double { didSet { defaults.set(temperature, forKey: Keys.temperature) } }
    @Published var topP: Double { didSet { defaults.set(topP, forKey: Keys.topP) } }
    @Published var topK: Int { didSet { defaults.set(topK, forKey: Keys.topK) } }
    @Published var minP: Double { didSet { defaults.set(minP, forKey: Keys.minP) } }
    @Published var repeatPenalty: Double { didSet { defaults.set(repeatPenalty, forKey: Keys.repeatPenalty) } }
    @Published var maxTokens: Int { didSet { defaults.set(maxTokens, forKey: Keys.maxTokens) } }
    @Published var contextLength: Int { didSet { defaults.set(contextLength, forKey: Keys.contextLength) } }
    @Published var enableThinking: Bool { didSet { defaults.set(enableThinking, forKey: Keys.enableThinking) } }
    @Published var autoLoadOnLaunch: Bool { didSet { defaults.set(autoLoadOnLaunch, forKey: Keys.autoLoadOnLaunch) } }

    private let defaults: UserDefaults

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let storedPrompt = defaults.string(forKey: Keys.systemPrompt) ?? Self.defaultSystemPrompt
        self.systemPrompt = storedPrompt

        let storedTemp = defaults.object(forKey: Keys.temperature) as? Double ?? 0.7
        self.temperature = min(max(storedTemp, 0.0), 2.0)

        let storedTopP = defaults.object(forKey: Keys.topP) as? Double ?? 0.9
        self.topP = min(max(storedTopP, 0.05), 1.0)

        let storedTopK = defaults.object(forKey: Keys.topK) as? Int ?? 40
        self.topK = min(max(storedTopK, 0), 200)

        let storedMinP = defaults.object(forKey: Keys.minP) as? Double ?? 0.05
        self.minP = min(max(storedMinP, 0.0), 1.0)

        let storedPenalty = defaults.object(forKey: Keys.repeatPenalty) as? Double ?? 1.1
        self.repeatPenalty = min(max(storedPenalty, 1.0), 1.5)

        let storedMaxTokens = defaults.object(forKey: Keys.maxTokens) as? Int ?? 1024
        self.maxTokens = min(max(storedMaxTokens, 64), 4096)

        let storedContext = defaults.object(forKey: Keys.contextLength) as? Int ?? 4096
        let options = [2048, 4096, 8192]
        self.contextLength = options.contains(storedContext) ? storedContext : 4096

        self.enableThinking = defaults.bool(forKey: Keys.enableThinking)
        self.autoLoadOnLaunch = defaults.object(forKey: Keys.autoLoadOnLaunch) as? Bool ?? true
    }

    /// Current settings mapped onto the llama.cpp sampler wrapper.
    var samplingOptions: SamplingOptions {
        SamplingOptions(
            temperature: Float(temperature),
            topP: Float(topP),
            topK: Int32(topK),
            minP: Float(minP),
            repeatPenalty: Float(repeatPenalty),
            repeatLastN: 64,
            maxTokens: maxTokens,
            seed: 0,
            enableThinking: enableThinking
        )
    }

    /// Set the inference backend (local, remote, auto)
    func setInferenceBackend(_ backend: String) {
        defaults.set(backend, forKey: Keys.inferenceBackend)
    }

    /// Get the inference backend
    func getInferenceBackend() -> String {
        return defaults.string(forKey: Keys.inferenceBackend) ?? "auto"
    }

    /// Restore defaults (except auto-load behavior is reset too).
    func resetToDefaults() {
        systemPrompt = Self.defaultSystemPrompt
        temperature = 0.7
        topP = 0.9
        topK = 40
        minP = 0.05
        repeatPenalty = 1.1
        maxTokens = 1024
        contextLength = 4096
        enableThinking = false
        autoLoadOnLaunch = true
        setInferenceBackend("auto")
    }
}
