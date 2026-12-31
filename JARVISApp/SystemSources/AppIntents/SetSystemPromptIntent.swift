//
//  SetSystemPromptIntent.swift
//  JARVISApp
//
//  Set custom system prompt for current or new conversations.
//

import Foundation
import AppIntents

@available(iOS 16.0, *)
@preconcurrency
struct SetSystemPromptIntent: AppIntent {
    static let title: LocalizedStringResource = "Set JARVIS System Prompt"
    static let description = IntentDescription(
        "Set a custom system prompt for the current conversation or as the global default.",
        categoryName: "Settings",
        searchKeywords: ["system", "prompt", "persona", "instructions", "behavior"]
    )

    @Parameter(title: "Prompt", description: "The system prompt text")
    var prompt: String

    @Parameter(title: "Scope", description: "Where to apply the prompt", default: .currentConversation)
    var scope: PromptScope

    @Parameter(title: "Save as Default", description: "Also save as global default for new conversations", default: false)
    var saveAsDefault: Bool

    public init() {}

    public init(prompt: String, scope: PromptScope = .currentConversation, saveAsDefault: Bool = false) {
        self.prompt = prompt
        self.scope = scope
        self.saveAsDefault = saveAsDefault
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let appState = await MainActor.run { AppState.shared }
        let inferenceSettings = await MainActor.run { InferenceSettings.shared }

        guard !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw IntentError("System prompt cannot be empty")
        }

        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)

        switch scope {
        case .currentConversation:
            guard let conv = await MainActor.run ({ appState.activeConversation }) else {
                throw IntentError("No active conversation. Start a chat first.")
            }
            await MainActor.run { conv.systemPrompt = trimmedPrompt }
            await MainActor.run { appState.memoryManager.save() }

            if saveAsDefault {
                await MainActor.run { inferenceSettings.systemPrompt = trimmedPrompt }
            }

            return .result(
                value: "System prompt set for '\(conv.title)'\(saveAsDefault ? " and saved as default" : "")",
                dialog: "System prompt updated for current conversation."
            )

        case .globalDefault:
            await MainActor.run { inferenceSettings.systemPrompt = trimmedPrompt }
            return .result(
                value: "Global default system prompt updated",
                dialog: "Default system prompt saved."
            )

        case .newConversation:
            // Create a new conversation with this prompt
            let conv = await MainActor.run { appState.memoryManager.createConversation(title: "New Conversation") }
            await MainActor.run { conv.systemPrompt = trimmedPrompt }
            await MainActor.run { appState.memoryManager.save() }
            await MainActor.run {
                appState.conversations.insert(conv, at: 0)
                appState.activeConversation = conv
            }

            if saveAsDefault {
                await MainActor.run { inferenceSettings.systemPrompt = trimmedPrompt }
            }

            return .result(
                value: "Created new conversation with custom system prompt\(saveAsDefault ? " (also saved as default)" : "")",
                dialog: "New conversation ready with your prompt."
            )
        }
    }
}

@available(iOS 16.0, *)
enum PromptScope: String, AppEnum, CaseIterable, Sendable {
    case currentConversation = "currentConversation"
    case globalDefault = "globalDefault"
    case newConversation = "newConversation"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Prompt Scope"
    static var caseDisplayRepresentations: [PromptScope: DisplayRepresentation] = [
        .currentConversation: "Current Conversation",
        .globalDefault: "Global Default",
        .newConversation: "New Conversation"
    ]
}

/// Intent to reset system prompt to default
@available(iOS 16.0, *)
@preconcurrency
struct ResetSystemPromptIntent: AppIntent {
    static let title: LocalizedStringResource = "Reset JARVIS System Prompt"
    static let description = IntentDescription("Reset system prompt to the default JARVIS persona")

    @Parameter(title: "Scope", description: "What to reset", default: .currentConversation)
    var scope: PromptScope

    public init() {}

    public init(scope: PromptScope = .currentConversation) {
        self.scope = scope
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let appState = await MainActor.run { AppState.shared }
        let inferenceSettings = await MainActor.run { InferenceSettings.shared }
        let defaultPrompt = InferenceSettings.defaultSystemPrompt

        switch scope {
        case .currentConversation:
            guard let conv = await MainActor.run ({ appState.activeConversation }) else {
                throw IntentError("No active conversation")
            }
            await MainActor.run { conv.systemPrompt = nil }
            await MainActor.run { appState.memoryManager.save() }
            return .result(
                value: "Reset system prompt for '\(conv.title)' to default",
                dialog: "System prompt reset to default."
            )

        case .globalDefault:
            await MainActor.run { inferenceSettings.resetToDefaults() }
            return .result(
                value: "Global default system prompt reset to JARVIS default",
                dialog: "Default prompt restored."
            )

        case .newConversation:
            return .result(
                value: "New conversations already use the default prompt",
                dialog: "New conversations use the default prompt."
            )
        }
    }
}

/// Intent to get current system prompt
@available(iOS 16.0, *)
@preconcurrency
struct GetSystemPromptIntent: AppIntent {
    static let title: LocalizedStringResource = "Get JARVIS System Prompt"
    static let description = IntentDescription("View the current system prompt")

    @Parameter(title: "Scope", description: "Which prompt to view", default: .currentConversation)
    var scope: PromptScope

    public init() {}

    public init(scope: PromptScope = .currentConversation) {
        self.scope = scope
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let appState = await MainActor.run { AppState.shared }
        let inferenceSettings = await MainActor.run { InferenceSettings.shared }

        let prompt: String
        let source: String

        switch scope {
        case .currentConversation:
            if let conv = await MainActor.run ({ appState.activeConversation }),
               let convPrompt = conv.systemPrompt, !convPrompt.isEmpty {
                prompt = convPrompt
                source = "Conversation: \(conv.title)"
            } else {
                prompt = inferenceSettings.systemPrompt
                source = "Global Default (conversation has no custom prompt)"
            }
        case .globalDefault:
            prompt = inferenceSettings.systemPrompt
            source = "Global Default"
        case .newConversation:
            prompt = inferenceSettings.systemPrompt
            source = "Default for New Conversations"
        }

        return .result(
            value: "\(source)\n\n\(prompt)",
            dialog: "Current system prompt from \(source.lowercased()).",
            view: SystemPromptView(prompt: prompt, source: source)
        )
    }
}

@available(iOS 16.0, *)
struct SystemPromptView: View {
    let prompt: String
    let source: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "text.bubble.fill")
                    .foregroundColor(.purple)
                Text("System Prompt")
                    .font(.headline)
                Spacer()
            }

            Text(source)
                .font(.caption)
                .foregroundColor(.secondary)

            ScrollView {
                Text(prompt)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 250)
            .padding(12)
            .background(Color(UIColor.tertiarySystemBackground))
            .cornerRadius(10)
        }
        .padding()
    }
}

/// Preset system prompts
@available(iOS 16.0, *)
struct SystemPromptPreset: Identifiable, Sendable {
    let id: String
    let name: String
    let description: String
    let prompt: String
}

@available(iOS 16.0, *)
let systemPromptPresets: [SystemPromptPreset] = [
    SystemPromptPreset(
        id: "default",
        name: "JARVIS Default",
        description: "Sharp, helpful on-device AI assistant",
        prompt: "You are JARVIS, a sharp, helpful on-device AI assistant. Be accurate, concise, and honest when you are unsure."
    ),
    SystemPromptPreset(
        id: "coding",
        name: "Code Expert",
        description: "Senior software engineer specializing in Swift, Python, Rust",
        prompt: "You are a senior software engineer. Provide clean, idiomatic code with explanations. Follow best practices for the language. Include error handling and tests where appropriate."
    ),
    SystemPromptPreset(
        id: "creative",
        name: "Creative Writer",
        description: "Creative writing assistant for stories, scripts, content",
        prompt: "You are a creative writing assistant. Help with storytelling, character development, dialogue, and narrative structure. Be imaginative and engaging."
    ),
    SystemPromptPreset(
        id: "analyst",
        name: "Data Analyst",
        description: "Analytical thinking for data, research, insights",
        prompt: "You are a data analyst. Break down complex problems, provide structured analysis, cite sources, and present actionable insights with evidence."
    ),
    SystemPromptPreset(
        id: "teacher",
        name: "Teacher/Tutor",
        description: "Patient educator for learning new concepts",
        prompt: "You are a patient teacher. Explain concepts clearly with examples, analogies, and step-by-step breakdowns. Encourage questions and check understanding."
    ),
    SystemPromptPreset(
        id: "minimal",
        name: "Minimal",
        description: "No persona, direct responses only",
        prompt: "Answer directly and concisely. No preamble, no persona, no formatting unless asked."
    )
]

/// Intent to apply a preset system prompt
@available(iOS 16.0, *)
@preconcurrency
struct ApplySystemPromptPresetIntent: AppIntent {
    static let title: LocalizedStringResource = "Apply JARVIS Prompt Preset"
    static let description = IntentDescription("Apply a predefined system prompt preset")

    @Parameter(title: "Preset", description: "Preset to apply")
    var preset: SystemPromptPresetEntity

    @Parameter(title: "Scope", description: "Where to apply", default: .currentConversation)
    var scope: PromptScope

    public init() {}

    public init(preset: SystemPromptPresetEntity, scope: PromptScope = .currentConversation) {
        self.preset = preset
        self.scope = scope
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let presetData = systemPromptPresets.first { $0.id == preset.id }
        guard let presetData else {
            throw IntentError("Preset not found")
        }

        let intent = SetSystemPromptIntent(prompt: presetData.prompt, scope: scope, saveAsDefault: false)
        return try await intent.perform()
    }
}

/// Entity for system prompt presets
@available(iOS 16.0, *)
struct SystemPromptPresetEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "System Prompt Preset"
    static let defaultQuery = SystemPromptPresetQuery()

    let id: String
    let name: String
    let description: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: description,
            image: .init(systemName: "text.bubble")
        )
    }
}

@available(iOS 16.0, *)
struct SystemPromptPresetQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [SystemPromptPresetEntity] {
        return identifiers.compactMap { id in
            systemPromptPresets.first(where: { $0.id == id }).map { preset in
                SystemPromptPresetEntity(id: preset.id, name: preset.name, description: preset.description)
            }
        }
    }

    func suggestedEntities() async throws -> [SystemPromptPresetEntity] {
        return systemPromptPresets.map { preset in
            SystemPromptPresetEntity(id: preset.id, name: preset.name, description: preset.description)
        }
    }
}
