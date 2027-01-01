import Foundation
import AppIntents

/// JARVIS App Intents for Siri and Shortcuts integration
@MainActor
final class JARVISIntentDonator: ObservableObject {
    static let shared = JARVISIntentDonator()

    private init() {}

    func donateAllIntents() {
        donateIntent(JARVISStartVoiceIntent())
        donateIntent(JARVISSendMessageIntent(message: "Hello JARVIS"))
        donateIntent(JARVISSwitchModelIntent(model: "Qwen 3.5 3B"))
        donateIntent(JARVISRunDiagnosticsIntent())
        donateIntent(JARVISGetStatusIntent())
    }

    private func donateIntent<Intent: AppIntent>(_ intent: Intent) {
        Task {
            try? await intent.donate()
        }
    }

    func donateVoiceSessionStarted() {
        let intent = JARVISStartVoiceIntent()
        Task { try? await intent.donate() }
    }

    func donateMessageSent(_ message: String) {
        let intent = JARVISSendMessageIntent(message: message)
        Task { try? await intent.donate() }
    }

    func donateModelSwitched(_ model: String) {
        let intent = JARVISSwitchModelIntent(model: model)
        Task { try? await intent.donate() }
    }

    func donateDiagnosticsRun() {
        let intent = JARVISRunDiagnosticsIntent()
        Task { try? await intent.donate() }
    }
}

// MARK: - Widget Intents

struct JARVISWidgetConfigurationIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "JARVIS Widget"
    static var description: IntentDescription = "Configure the JARVIS widget"

    @Parameter(title: "Widget Type", default: .status)
    var widgetType: WidgetType

    enum WidgetType: String, AppEnum {
        case status = "Status"
        case model = "Model"
        case voice = "Voice"
        case quickActions = "Quick Actions"

        static var typeDisplayRepresentation: TypeDisplayRepresentation = "Widget Type"
        static var caseDisplayRepresentations: [WidgetType: DisplayRepresentation] = [
            .status: "Status",
            .model: "Model Info",
            .voice: "Voice Control",
            .quickActions: "Quick Actions"
        ]
    }
}

// MARK: - Live Activity Intents

struct JARVISLiveActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "JARVIS Live Activity"
    static var description: IntentDescription = "Configure JARVIS Live Activity"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Session ID")
    var sessionId: String

    init() {}

    init(sessionId: String) {
        self.sessionId = sessionId
    }

    func perform() async throws -> some IntentResult {
        return .result()
    }
}
