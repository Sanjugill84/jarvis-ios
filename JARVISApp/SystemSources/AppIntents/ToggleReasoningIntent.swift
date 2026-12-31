//
//  ToggleReasoningIntent.swift
//  JARVISApp
//
//  Enable/disable thinking/reasoning mode for compatible models.
//

import Foundation
import AppIntents

@available(iOS 16.0, *)
@preconcurrency
struct ToggleReasoningIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle JARVIS Reasoning"
    static let description = IntentDescription(
        "Enable or disable thinking/reasoning mode for models that support it (e.g., Qwen 3.5).",
        categoryName: "Settings",
        searchKeywords: ["reasoning", "thinking", "chain of thought", "cot", "qwen"]
    )

    @Parameter(title: "Action", description: "Enable or disable reasoning")
    var action: ReasoningAction

    @Parameter(title: "Show Reasoning", description: "Display reasoning output in chat", default: true)
    var showReasoning: Bool

    public init() {}

    public init(action: ReasoningAction, showReasoning: Bool = true) {
        self.action = action
        self.showReasoning = showReasoning
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let inferenceSettings = await MainActor.run { InferenceSettings.shared }
        let inferenceManager = await MainActor.run { AppState.shared.inferenceManager }
        let runtimeInfo = await MainActor.run { inferenceManager.runtimeInfo }

        let supportsReasoning = runtimeInfo?.isQwen35 == true

        switch action {
        case .enable:
            if !supportsReasoning {
                return .result(
                    value: "Current model (\(runtimeInfo?.modelName ?? "unknown")) does not support reasoning mode. Reasoning is available on Qwen 3.5 models.",
                    dialog: "This model doesn't support reasoning."
                )
            }
            await MainActor.run { inferenceSettings.enableThinking = true }
            return .result(
                value: "Reasoning enabled. JARVIS will show thinking process for compatible models.\(showReasoning ? " Reasoning will be displayed." : "")",
                dialog: "Reasoning mode activated."
            )

        case .disable:
            await MainActor.run { inferenceSettings.enableThinking = false }
            return .result(
                value: "Reasoning disabled. JARVIS will respond directly without showing thinking process.",
                dialog: "Reasoning mode deactivated."
            )

        case .toggle:
            let newValue = !(await MainActor.run { inferenceSettings.enableThinking })
            await MainActor.run { inferenceSettings.enableThinking = newValue }
            return .result(
                value: "Reasoning \(newValue ? "enabled" : "disabled").",
                dialog: newValue ? "Reasoning mode on." : "Reasoning mode off."
            )

        case .status:
            let enabled = await MainActor.run { inferenceSettings.enableThinking }
            let modelSupports = supportsReasoning ? " (supported by current model)" : " (not supported by current model)"
            return .result(
                value: "Reasoning: \(enabled ? "Enabled" : "Disabled")\(modelSupports)\nShow reasoning output: \(showReasoning ? "Yes" : "No")",
                dialog: "Reasoning is currently \(enabled ? "on" : "off")."
            )
        }
    }
}

@available(iOS 16.0, *)
enum ReasoningAction: String, AppEnum, CaseIterable, Sendable {
    case enable = "enable"
    case disable = "disable"
    case toggle = "toggle"
    case status = "status"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Reasoning Action"
    static var caseDisplayRepresentations: [ReasoningAction: DisplayRepresentation] = [
        .enable: "Enable",
        .disable: "Disable",
        .toggle: "Toggle",
        .status: "Status"
    ]
}

/// Intent to configure reasoning parameters
@available(iOS 16.0, *)
@preconcurrency
struct ConfigureReasoningIntent: AppIntent {
    static let title: LocalizedStringResource = "Configure JARVIS Reasoning"
    static let description = IntentDescription("Fine-tune reasoning behavior parameters")

    @Parameter(title: "Thinking Budget", description: "Max tokens for reasoning (0 = unlimited)", default: 0)
    var thinkingBudget: Int

    @Parameter(title: "Reasoning Format", description: "How reasoning is formatted", default: .native)
    var format: ReasoningFormat

    @Parameter(title: "Auto Trigger", description: "Automatically use reasoning for complex queries", default: true)
    var autoTrigger: Bool

    public init() {}

    public init(thinkingBudget: Int = 0, format: ReasoningFormat = .native, autoTrigger: Bool = true) {
        self.thinkingBudget = max(0, thinkingBudget)
        self.format = format
        self.autoTrigger = autoTrigger
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let defaults = UserDefaults.standard
        defaults.set(thinkingBudget, forKey: "jarvis.reasoning.budget")
        defaults.set(format.rawValue, forKey: "jarvis.reasoning.format")
        defaults.set(autoTrigger, forKey: "jarvis.reasoning.autoTrigger")

        // These settings would be read by the inference pipeline
        // For now, we just store them

        return .result(
            value: """
            Reasoning configured:
            • Budget: \(thinkingBudget == 0 ? "Unlimited" : "\(thinkingBudget) tokens")
            • Format: \(format.displayName)
            • Auto-trigger: \(autoTrigger ? "On" : "Off")
            """,
            dialog: "Reasoning settings updated."
        )
    }
}

@available(iOS 16.0, *)
enum ReasoningFormat: String, AppEnum, CaseIterable, Sendable {
    case native = "native"
    case structured = "structured"
    case hidden = "hidden"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Reasoning Format"
    static var caseDisplayRepresentations: [ReasoningFormat: DisplayRepresentation] = [
        .native: "Native (Model Default)",
        .structured: "Structured Blocks",
        .hidden: "Hidden (Internal Only)"
    ]

    var displayName: String {
        switch self {
        case .native: return "Native"
        case .structured: return "Structured"
        case .hidden: return "Hidden"
        }
    }
}

/// Intent to show reasoning for last response
@available(iOS 16.0, *)
@preconcurrency
struct ShowLastReasoningIntent: AppIntent {
    static let title: LocalizedStringResource = "Show JARVIS Reasoning"
    static let description = IntentDescription("Display the reasoning/thinking from the last response")

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let appState = await MainActor.run { AppState.shared }
        let inferenceManager = await MainActor.run { appState.inferenceManager }

        // In a real implementation, we'd store the last reasoning output
        // For now, check if there's thinking data in the last stats
        // The LlamaEngine emits thinkingStart/thinkingEnd events

        return .result(
            value: "Reasoning display not yet implemented in this version. Enable 'Show Reasoning' in settings to see thinking in real-time during generation.",
            dialog: "Reasoning history not available yet.",
            view: ReasoningInfoView()
        )
    }
}

@available(iOS 16.0, *)
struct ReasoningInfoView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "brain")
                    .foregroundColor(.orange)
                Text("Reasoning Mode")
                    .font(.headline)
                Spacer()
            }

            Text("When enabled, compatible models (Qwen 3.5) will show their thinking process before the final answer.")
                .font(.body)
                .foregroundColor(.secondary)

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Supported Models:")
                    .font(.caption.weight(.medium))
                ForEach(["Qwen 3.5 1.5B", "Qwen 3.5 3B", "Qwen 3.5 7B"], id: \.self) { model in
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                            .font(.caption)
                        Text(model)
                            .font(.caption)
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Settings:")
                    .font(.caption.weight(.medium))
                SettingRow(name: "Enable Thinking", key: "jarvis.reasoning.enable")
                SettingRow(name: "Thinking Budget", key: "jarvis.reasoning.budget")
                SettingRow(name: "Reasoning Format", key: "jarvis.reasoning.format")
                SettingRow(name: "Auto Trigger", key: "jarvis.reasoning.autoTrigger")
            }
        }
        .padding()
    }
}

@available(iOS 16.0, *)
struct SettingRow: View {
    let name: String
    let key: String

    var body: some View {
        HStack {
            Text(name)
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
            Text(UserDefaults.standard.object(forKey: key) as? String ?? "Default")
                .font(.caption.monospaced())
                .foregroundColor(.tertiary)
        }
    }
}
