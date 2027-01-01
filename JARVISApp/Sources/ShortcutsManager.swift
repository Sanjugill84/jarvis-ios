import Foundation
import AppIntents

/// Shortcuts manager for JARVIS App Intents integration
@MainActor
final class ShortcutsManager: ObservableObject {
    static let shared = ShortcutsManager()

    @Published var isInitialized = false
    @Published var donatedIntents: [DonatedIntent] = []

    private init() {}

    func initialize() {
        guard !isInitialized else { return }
        
        donateIntents()
        isInitialized = true
    }

    private func donateIntents() {
        // Donate common intents to Siri/Shortcuts
        let intents: [any AppIntent] = [
            JARVISStartVoiceIntent(),
            JARVISSendMessageIntent(message: "Hello JARVIS"),
            JARVISSwitchModelIntent(model: "Qwen 3.5 3B"),
            JARVISRunDiagnosticsIntent(),
            JARVISGetStatusIntent()
        ]

        for intent in intents {
            Task {
                try? await intent.donate()
            }
        }
    }

    func donateSpecificIntent(_ intent: any AppIntent) {
        Task {
            try? await intent.donate()
        }
    }
}

// MARK: - App Intents

struct JARVISStartVoiceIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Voice Session"
    static var description: IntentDescription = "Start a voice interaction session with JARVIS"

    func perform() async throws -> some IntentResult {
        // Implementation would trigger voice session
        return .result()
    }
}

struct JARVISSendMessageIntent: AppIntent {
    static var title: LocalizedStringResource = "Send Message to JARVIS"
    static var description: IntentDescription = "Send a text message to JARVIS"

    @Parameter(title: "Message")
    var message: String

    init() {}

    init(message: String) {
        self.message = message
    }

    func perform() async throws -> some IntentResult {
        // Implementation would send message
        return .result()
    }
}

struct JARVISSwitchModelIntent: AppIntent {
    static var title: LocalizedStringResource = "Switch JARVIS Model"
    static var description: IntentDescription = "Switch the active JARVIS model"

    @Parameter(title: "Model")
    var model: String

    init() {}

    init(model: String) {
        self.model = model
    }

    func perform() async throws -> some IntentResult {
        // Implementation would switch model
        return .result()
    }
}

struct JARVISRunDiagnosticsIntent: AppIntent {
    static var title: LocalizedStringResource = "Run JARVIS Diagnostics"
    static var description: IntentDescription = "Run system diagnostics on JARVIS"

    func perform() async throws -> some IntentResult {
        // Implementation would run diagnostics
        return .result()
    }
}

struct JARVISGetStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Get JARVIS Status"
    static var description: IntentDescription = "Get the current status of JARVIS"

    func perform() async throws -> some IntentResult {
        // Implementation would return status
        return .result()
    }
}

// MARK: - Donated Intent Record

struct DonatedIntent: Identifiable {
    let id = UUID()
    let intentType: String
    let donatedAt: Date
    let parameters: [String: String]
}