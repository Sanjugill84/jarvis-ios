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

// MARK: - App Intents

struct JARVISStartVoiceIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Voice Session"
    static var description: IntentDescription = "Start a voice interaction session with JARVIS"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            VoiceManager.shared.startListening { _ in }
        }
        return .result()
    }
}

struct JARVISSendMessageIntent: AppIntent {
    static var title: LocalizedStringResource = "Send Message to JARVIS"
    static var description: IntentDescription = "Send a text message to JARVIS"
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Message", description: "The message to send")
    var message: String

    init(message: String = "") {
        self.message = message
    }

    func perform() async throws -> some IntentResult {
        // Would send message via AppState
        return .result()
    }
}

struct JARVISSwitchModelIntent: AppIntent {
    static var title: LocalizedStringResource = "Switch JARVIS Model"
    static var description: IntentDescription = "Switch the active JARVIS model"
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Model", description: "The model to switch to")
    var model: String

    init(model: String = "") {
        self.model = model
    }

    func perform() async throws -> some IntentResult {
        // Would switch model via AppState
        return .result()
    }
}

struct JARVISRunDiagnosticsIntent: AppIntent {
    static var title: LocalizedStringResource = "Run JARVIS Diagnostics"
    static var description: IntentDescription = "Run system diagnostics on JARVIS"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        // Would run diagnostics via AppState
        return .result()
    }
}

struct JARVISGetStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Get JARVIS Status"
    static var description: IntentDescription = "Get the current status of JARVIS"
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        let status = "JARVIS is running. Model: \(AppState.shared.currentModel?.name ?? "None"). MCP: \(AppState.shared.mcpConnected ? "Connected" : "Disconnected")"
        return .result(value: status)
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

struct JARVISLiveActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "JARVIS Live Activity"
    static var description: IntentDescription = "Configure JARVIS Live Activity"

    @Parameter(title: "Session ID")
    var sessionId: String
}

// MARK: - Control Intents

struct JARVISControlIntent: ControlWidgetIntent {
    static var title: LocalizedStringResource = "JARVIS Control"
    static var description: IntentDescription = "JARVIS Control Center widget"

    @Parameter(title: "Action", default: .voice)
    var action: ControlAction

    enum ControlAction: String, AppEnum {
        case voice = "Voice Session"
        case chat = "Quick Chat"
        case model = "Switch Model"
        case mcp = "Toggle MCP"
        case diagnostics = "Run Diagnostics"

        static var typeDisplayRepresentation: TypeDisplayRepresentation = "Control Action"
        static var caseDisplayRepresentations: [ControlAction: DisplayRepresentation] = [
            .voice: "Voice Session",
            .chat: "Quick Chat",
            .model: "Switch Model",
            .mcp: "Toggle MCP",
            .diagnostics: "Run Diagnostics"
        ]
    }
}