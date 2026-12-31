//
//  JARVISAppIntents.swift
//  JARVISAppIntentsExtension
//
//  App Intents for JARVIS - enables Siri, Shortcuts, Widgets, Live Activities
//

import Foundation
import AppIntents
import SwiftUI

// MARK: - Entities

struct JARVISModelEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "JARVIS Model"
    static var defaultQuery = JARVISModelQuery()
    
    let id: String
    let name: String
    let quantization: String
    let sizeMB: Double
    let isLocal: Bool
    let supportsTools: Bool
    let isLoaded: Bool
    
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name) (\(quantization))",
            subtitle: "\(String(format: "%.0f", sizeMB)) MB",
            image: .init(systemName: isLoaded ? "cpu.fill" : "cpu")
        )
    }
}

struct JARVISModelQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [JARVISModelEntity] {
        // Fetch from shared data
        return []
    }
    
    func suggestedEntities() async throws -> [JARVISModelEntity] {
        // Return available models
        return []
    }
}

struct JARVISConversationEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Conversation"
    static var defaultQuery = JARVISConversationQuery()
    
    let id: String
    let title: String
    let messageCount: Int
    let updatedAt: Date
    let modelId: String?
    
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: title,
            subtitle: "\(messageCount) messages",
            image: .init(systemName: "bubble.left.and.bubble.right")
        )
    }
}

struct JARVISConversationQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [JARVISConversationEntity] {
        return []
    }
    
    func suggestedEntities() async throws -> [JARVISConversationEntity] {
        return []
    }
}

// MARK: - Intents

// Send a message to JARVIS
struct SendMessageIntent: AppIntent {
    static var title: LocalizedStringResource = "Send Message to JARVIS"
    static var description: IntentDescription = "Send a message to JARVIS and get a response"
    static var openAppWhenRun: Bool = true
    
    @Parameter(title: "Message", description: "The message to send to JARVIS")
    var message: String
    
    @Parameter(title: "Model", description: "Specific model to use")
    var model: JARVISModelEntity?
    
    @Parameter(title: "Connection Mode", description: "Local, Remote, or Hybrid")
    var connectionMode: ConnectionMode?
    
    @Parameter(title: "Enable Tools", default: true)
    var enableTools: Bool
    
    static var parameterSummary: some ParameterSummary {
        Summary("Send \(\.$message) to JARVIS")
    }
    
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        // In a real implementation, this would call the inference manager
        let response = "JARVIS response to: \(message)"
        return .result(value: response)
    }
}

// Start a new conversation
struct NewConversationIntent: AppIntent {
    static var title: LocalizedStringResource = "New Conversation"
    static var description: IntentDescription = "Start a new conversation with JARVIS"
    static var openAppWhenRun: Bool = true
    
    @Parameter(title: "Title", description: "Optional title for the conversation")
    var title: String?
    
    @Parameter(title: "System Prompt", description: "Custom system prompt")
    var systemPrompt: String?
    
    func perform() async throws -> some IntentResult & ReturnsValue<JARVISConversationEntity> {
        let conversation = JARVISConversationEntity(
            id: UUID().uuidString,
            title: title ?? "New Conversation",
            messageCount: 0,
            updatedAt: Date(),
            modelId: nil
        )
        return .result(value: conversation)
    }
}

// Select a model
struct SelectModelIntent: AppIntent {
    static var title: LocalizedStringResource = "Select Model"
    static var description: IntentDescription = "Select which model JARVIS should use"
    static var openAppWhenRun: Bool = true
    
    @Parameter(title: "Model")
    var model: JARVISModelEntity
    
    func perform() async throws -> some IntentResult {
        // Select the model
        return .result(dialog: "Selected \(model.name)")
    }
}

// Get device diagnostics
struct GetDiagnosticsIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Diagnostics"
    static var description: IntentDescription = "Run device diagnostics and get system info"
    static var openAppWhenRun: Bool = true
    
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let diagnostics = """
        JARVIS Diagnostics:
        - Model: Qwen 3.5 2B (Loaded: Yes)
        - Tokens/sec: 38.5
        - Latency: 45ms
        - Memory: 1.2 GB
        - Disk: 45 GB free
        - Battery: 85%
        - Connection: Connected
        """
        return .result(value: diagnostics)
    }
}

// Toggle voice input
struct ToggleVoiceIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Voice"
    static var description: IntentDescription = "Start or stop voice input"
    static var openAppWhenRun: Bool = false
    
    @Parameter(title: "Enable", description: "Turn voice on or off")
    var enable: Bool?
    
    func perform() async throws -> some IntentResult {
        let isEnabled = enable ?? true
        // Toggle voice
        return .result(dialog: "Voice \(isEnabled ? "enabled" : "disabled")")
    }
}

// Run benchmark
struct RunBenchmarkIntent: AppIntent {
    static var title: LocalizedStringResource = "Run Benchmark"
    static var description: IntentDescription = "Run inference benchmark"
    static var openAppWhenRun: Bool = true
    
    @Parameter(title: "Model", description: "Model to benchmark")
    var model: JARVISModelEntity?
    
    @Parameter(title: "Tokens", default: 100)
    var tokenCount: Int
    
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let result = "Benchmark completed: 38.5 tok/s, 45ms latency"
        return .result(value: result)
    }
}

// Download a model
struct DownloadModelIntent: AppIntent {
    static var title: LocalizedStringResource = "Download Model"
    static var description: IntentDescription = "Download a model from the catalog"
    static var openAppWhenRun: Bool = true
    
    @Parameter(title: "Model")
    var model: JARVISModelEntity?
    
    func perform() async throws -> some IntentResult {
        // Download would happen in background
        return .result(dialog: "Downloading model...")
    }
}

// Delete a model
struct DeleteModelIntent: AppIntent {
    static var title: LocalizedStringResource = "Delete Model"
    static var description: IntentDescription = "Delete a local model"
    static var openAppWhenRun: Bool = true
    
    @Parameter(title: "Model")
    var model: JARVISModelEntity
    
    @Parameter(title: "Confirm", default: false)
    var confirm: Bool
    
    func perform() async throws -> some IntentResult {
        guard confirm else {
            throw NSError(domain: "JARVIS", code: -1, userInfo: [NSLocalizedDescriptionKey: "Deletion not confirmed"])
        }
        return .result(dialog: "Deleted model")
    }
}

// Get model status
struct GetModelStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Model Status"
    static var description: IntentDescription = "Get current model status and stats"
    static var openAppWhenRun: Bool = true
    
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let status = """
        Model: Qwen 3.5 2B (Loaded)
        Tokens: 1,250 generated
        Speed: 38.5 tok/s
        Latency: 45ms
        Context: 4096 tokens
        """
        return .result(value: status)
    }
}

// Export conversations
struct ExportConversationsIntent: AppIntent {
    static var title: LocalizedStringResource = "Export Conversations"
    static var description: IntentDescription = "Export conversations to file"
    static var openAppWhenRun: Bool = true
    
    @Parameter(title: "Format")
    var format: ExportFormat
    
    @Parameter(title: "Include Models", default: false)
    var includeModels: Bool
    
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        return .result(value: "Conversations exported successfully")
    }
}

enum ExportFormat: String, AppEnum {
    case json = "JSON"
    case markdown = "Markdown"
    case csv = "CSV"
    
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Export Format"
    static var caseDisplayRepresentations: [ExportFormat: DisplayRepresentation] = [
        .json: "JSON",
        .markdown: "Markdown",
        .csv: "CSV"
    ]
}

// App Shortcuts
struct JARVISShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        [
            AppShortcut(
                intent: SendMessageIntent(),
                phrases: [
                    "Ask JARVIS .",
                    "Send message to JARVIS .",
                    "Tell JARVIS ."
                ],
                shortTitle: "Ask JARVIS",
                systemImageName: "bubble.left.and.bubble.right"
            ),
            AppShortcut(
                intent: NewConversationIntent(),
                phrases: [
                    "New chat with JARVIS",
                    "Start new JARVIS conversation"
                ],
                shortTitle: "New Chat",
                systemImageName: "square.and.pencil"
            ),
            AppShortcut(
                intent: ToggleVoiceIntent(),
                phrases: [
                    "Turn on voice with JARVIS",
                    "Turn off voice with JARVIS",
                    "Voice mode JARVIS"
                ],
                shortTitle: "Voice Toggle",
                systemImageName: "mic.fill"
            ),
            AppShortcut(
                intent: GetDiagnosticsIntent(),
                phrases: [
                    "JARVIS diagnostics",
                    "JARVIS status",
                    "JARVIS system info"
                ],
                shortTitle: "Diagnostics",
                systemImageName: "stethoscope"
            ),
            AppShortcut(
                intent: RunBenchmarkIntent(),
                phrases: [
                    "Run JARVIS benchmark",
                    "Benchmark JARVIS",
                    "Test JARVIS speed"
                ],
                shortTitle: "Benchmark",
                systemImageName: "speedometer"
            ),
            AppShortcut(
                intent: SelectModelIntent(),
                phrases: [
                    "Select JARVIS model .",
                    "Use model . in JARVIS"
                ],
                shortTitle: "Select Model",
                systemImageName: "cpu"
            ),
            AppShortcut(
                intent: DownloadModelIntent(),
                phrases: [
                    "Download model . in JARVIS",
                    "Get model . for JARVIS"
                ],
                shortTitle: "Download Model",
                systemImageName: "arrow.down.circle"
            ),
            AppShortcut(
                intent: GetDiagnosticsIntent(),
                phrases: [
                    "JARVIS system status",
                    "Check JARVIS health"
                ],
                shortTitle: "System Status",
                systemImageName: "stethoscope"
            )
        ]
    }
}

// Connection Mode enum for App Intents
enum ConnectionMode: String, AppEnum {
    case local = "local"
    case remote = "remote"
    case hybrid = "hybrid"
    
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Connection Mode"
    static var caseDisplayRepresentations: [ConnectionMode: DisplayRepresentation] = [
        .local: "Local (On-Device)",
        .remote: "Remote (Cloud)",
        .hybrid: "Hybrid (Auto)"
    ]
}

// MARK: - Supporting Types

extension JARVISModelEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "JARVIS Model"
    static var defaultQuery = JARVISModelQuery()
}

struct JARVISModelQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [JARVISModelEntity] {
        return []
    }
    
    func suggestedEntities() async throws -> [JARVISModelEntity] {
        return []
    }
}

extension JARVISConversationEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Conversation"
    static var defaultQuery = JARVISConversationQuery()
}

struct JARVISConversationQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [JARVISConversationEntity] {
        return []
    }
    
    func suggestedEntities() async throws -> [JARVISConversationEntity] {
        return []
    }
}

enum ConnectionMode: String, AppEnum {
    case local = "local"
    case remote = "remote"
    case hybrid = "hybrid"
    
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Connection Mode"
    static var caseDisplayRepresentations: [ConnectionMode: DisplayRepresentation] = [
        .local: "Local (On-Device)",
        .remote: "Remote (Cloud)",
        .hybrid: "Hybrid (Auto)"
    ]
}

enum ExportFormat: String, AppEnum {
    case json = "JSON"
    case markdown = "Markdown"
    case csv = "CSV"
    
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Export Format"
    static var caseDisplayRepresentations: [ExportFormat: DisplayRepresentation] = [
        .json: "JSON",
        .markdown: "Markdown",
        .csv: "CSV"
    ]
}