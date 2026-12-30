//
//  JARVISAppIntents.swift
//  JARVISApp
//
//  JARVIS App Intents — Siri, Shortcuts, and Spotlight integration.
//  Enables:
//   - "Hey Siri, ask JARVIS" voice commands
//   - Shortcuts app actions
//   - Spotlight search integration
//   - Home Screen widgets (when implemented)
//  Requires: App Intents framework, user permission for Siri.
//  Available on free Personal Team (no paid developer account needed).
//

import Foundation
import AppIntents

// MARK: - JARVIS App Intents

/// Intent: Capture a thought to JARVIS memory.
/// Usage: "Hey Siri, capture a thought" or Shortcuts action.
@available(iOS 16.0, *)
@preconcurrency
struct CaptureThoughtIntent: AppIntent {
    static let title: LocalizedStringResource = "Capture Thought to JARVIS"
    static let description = IntentDescription("Save a thought, idea, or insight to JARVIS persistent memory.")

    @Parameter(title: "Thought", description: "The thought or idea to save.")
    var thought: String

    @Parameter(title: "Importance", description: "Importance level (0.0 to 2.0).", default: 1.0)
    var importance: Double

    @Parameter(title: "Source", description: "Where this thought came from.", default: "siri")
    var source: String

    public init() {}

    public init(thought: String, importance: Double = 1.0, source: String = "siri") {
        self.thought = thought
        self.importance = importance
        self.source = source
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        // Execute the CaptureThoughtTool via the tool manager
        var input = ToolInput()
        input.parameters["thought"] = AnyCodable(thought)
        input.parameters["importance"] = AnyCodable(importance)
        input.parameters["source"] = AnyCodable(source)

        let result = await JARVISToolManager.shared.execute(
            toolId: CaptureThoughtTool.toolId,
            input: input
        )

        if result.success, let output = result.output {
            let thoughtId = output.result["thoughtId"]?.value as? String ?? "unknown"
            return .result(value: "Thought saved to JARVIS memory (ID: \(thoughtId))")
        } else {
            throw IntentError("Failed to save thought: \(result.error ?? "unknown error")")
        }
    }
}

/// Intent: Start a research mission on the JARVIS backend.
/// Usage: "Hey Siri, start my JARVIS research mission"
@available(iOS 16.0, *)
@preconcurrency
struct StartResearchMissionIntent: AppIntent {
    static let title: LocalizedStringResource = "Start JARVIS Research Mission"
    static let description = IntentDescription("Start a research mission on the JARVIS backend agent network.")

    @Parameter(title: "Topic", description: "The research topic or question.")
    var topic: String

    @Parameter(title: "Priority", description: "Mission priority (P1=highest, P3=lowest).", default: "P2")
    var priority: String

    public init() {}

    public init(topic: String, priority: String = "P2") {
        self.topic = topic
        self.priority = priority
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        var input = ToolInput()
        input.parameters["topic"] = AnyCodable(topic)
        input.parameters["priority"] = AnyCodable(priority)
        input.parameters["maxAgents"] = AnyCodable(3)

        let result = await JARVISToolManager.shared.execute(
            toolId: StartResearchMissionTool.toolId,
            input: input
        )

        if result.success, let output = result.output {
            let missionId = output.result["missionId"]?.value as? String ?? "unknown"
            return .result(value: "Research mission started: \(missionId)")
        } else {
            throw IntentError("Failed to start mission: \(result.error ?? "unknown error")")
        }
    }
}

/// Intent: Search prior JARVIS conversations without sending them to a server.
/// Usage: "Search my JARVIS memory for ..."
@available(iOS 16.0, *)
@preconcurrency
struct SearchJARVISMemoryIntent: AppIntent {
    static let title: LocalizedStringResource = "Search JARVIS Memory"
    static let description = IntentDescription("Find relevant excerpts from your saved JARVIS conversations on this iPhone.")

    @Parameter(title: "Query", description: "A word, phrase, or question to search for.")
    var query: String

    public init() {}

    public init(query: String) {
        self.query = query
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let resultText = await MainActor.run {
            let hits = MemoryManager.shared.searchMemory(query: query, limit: 3)
            guard !hits.isEmpty else {
                return "No matching saved conversations were found on this iPhone."
            }

            return hits.enumerated().map { index, hit in
                "[\(index + 1)] \(hit.conversationTitle) — \(hit.timestamp.formatted(date: .abbreviated, time: .shortened))\n\(hit.excerpt)"
            }.joined(separator: "\n\n")
        }
        return .result(value: resultText)
    }
}

/// Intent: Search imported local JARVIS documents without sending them to a server.
@available(iOS 16.0, *)
@preconcurrency
struct SearchJARVISKnowledgeIntent: AppIntent {
    static let title: LocalizedStringResource = "Search JARVIS Documents"
    static let description = IntentDescription("Search your imported, encrypted JARVIS document library on this iPhone.")

    @Parameter(title: "Query", description: "A word, phrase or question to search for.")
    var query: String

    public init() {}

    public init(query: String) {
        self.query = query
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let resultText = await MainActor.run {
            let hits = LocalKnowledgeManager.shared.searchKnowledge(query: query, limit: 4)
            guard !hits.isEmpty else {
                return "No matching imported JARVIS documents were found on this iPhone."
            }
            return hits.enumerated().map { index, hit in
                "[\(index + 1)] \(hit.fileName)\n\(hit.excerpt)"
            }.joined(separator: "\n\n")
        }
        return .result(value: resultText)
    }
}

/// Intent: Check JARVIS status.
/// Usage: "Hey Siri, what is JARVIS working on?"
@available(iOS 16.0, *)
@preconcurrency
struct JARVISStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "JARVIS Status"
    static let description = IntentDescription("Check JARVIS current status and active tasks.")

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let modelLoaded = await MainActor.run { AppState.shared.inferenceManager.isModelLoaded }
        let mcpConnected = await MainActor.run { AppState.shared.mcpConnected }
        let online = await MainActor.run { AppState.shared.isOnline }
        let activeConvo = await MainActor.run { AppState.shared.activeConversation }

        var status = "JARVIS is "
        status += online ? "online" : "offline"
        status += ". Local model: \(modelLoaded ? "loaded" : "not loaded")"
        status += ". MCP: \(mcpConnected ? "connected" : "disconnected")"
        if let conv = activeConvo {
            let convTitle = await MainActor.run { conv.title }
            let convMessageCount = await MainActor.run { conv.messages.count }
            status += ". Active conversation: \(convTitle) (\(convMessageCount) messages)"
        }

        return .result(value: status)
    }
}

/// Intent: Resume the last task.
/// Usage: "Hey Siri, resume my last task"
@available(iOS 16.0, *)
@preconcurrency
struct ResumeLastTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Resume Last JARVIS Task"
    static let description = IntentDescription("Resume the most recent JARVIS task or conversation.")

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let conv = await MainActor.run {
            AppState.shared.activeConversation ?? AppState.shared.conversations.first
        }
        if let conv = conv {
            let convTitle = await MainActor.run { conv.title }
            let convMessageCount = await MainActor.run { conv.messages.count }
            return .result(value: "Resumed conversation: \(convTitle) with \(convMessageCount) messages")
        } else {
            return .result(value: "No active conversation. Start a new one with 'capture a thought'.")
        }
    }
}

// MARK: - App Shortcuts

/// Exposes core JARVIS actions directly in Siri and the Shortcuts app.
struct JARVISAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CaptureThoughtIntent(),
            phrases: ["Capture a thought with \(.applicationName)"],
            shortTitle: "Capture Thought",
            systemImageName: "lightbulb"
        )
        AppShortcut(
            intent: StartResearchMissionIntent(),
            phrases: ["Start a research mission with \(.applicationName)"],
            shortTitle: "Start Research",
            systemImageName: "scope"
        )
        AppShortcut(
            intent: SearchJARVISMemoryIntent(),
            phrases: ["Search my JARVIS memory with \(.applicationName)"],
            shortTitle: "Search Memory",
            systemImageName: "magnifyingglass"
        )
        AppShortcut(
            intent: SearchJARVISKnowledgeIntent(),
            phrases: ["Search my JARVIS documents with \.applicationName"],
            shortTitle: "Search Documents",
            systemImageName: "doc.text.magnifyingglass"
        )
        AppShortcut(
            intent: JARVISStatusIntent(),
            phrases: ["Check \(.applicationName) status"],
            shortTitle: "JARVIS Status",
            systemImageName: "waveform.path"
        )
        AppShortcut(
            intent: ResumeLastTaskIntent(),
            phrases: ["Resume my last task with \(.applicationName)"],
            shortTitle: "Resume Task",
            systemImageName: "arrow.clockwise"
        )
    }
}

// MARK: - App Intents Donation

/// Donate intents to the system so they appear in Siri and Shortcuts.
@available(iOS 16.0, *)
public final class JARVISIntentDonator: ObservableObject, Sendable {
    public static let shared = JARVISIntentDonator()

    private init() {}

    /// Donate all available JARVIS intents to the system.
    /// Call this on app launch to register intents with Siri/Shortcuts.
    /// App Intents declared as `AppIntent` are auto-discovered by the system;
    /// no manual INIntentDonationCenter donation is required (INIntent is
    /// unavailable on modern iOS).
    public func donateAllIntents() {
        // Intents are auto-registered by the App Intents framework.
    }

    /// Donate a specific intent (e.g., when user completes a task in app).
    /// App Intents are auto-discovered; no manual donation required.
    public func donate(_ intent: some AppIntent) {
        // Intents are auto-registered by the App Intents framework.
    }
}

// MARK: - Error

struct IntentError: Error, LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

// MARK: - AnyCodable re-export (ToolProtocol already defines this)
// The ToolProtocol.AnyCodable is used by ToolInput/ToolOutput.
