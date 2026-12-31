//
//  InferenceLiveActivity.swift
//  JARVISApp
//
//  Live Activity for active inference session showing real-time metrics.
//

import ActivityKit
import SwiftUI
import AppIntents

// MARK: - Live Activity Attributes

struct InferenceLiveActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var modelName: String
        var modelId: String
        var isGenerating: Bool
        var tokensGenerated: Int
        var tokensPerSecond: Double
        var currentToken: String
        var reasoning: String?
        var showReasoning: Bool
        var promptTokens: Int
        var totalTokens: Int
        var latencyMs: Double
        var quantization: String?
        var contextUsed: Int
        var contextTotal: Int
        var isComplete: Bool
        var errorMessage: String?
        var startTime: Date
    }

    let sessionId: String
    let conversationId: String?
    let modelName: String
    let modelId: String
    let quantization: String?
    let startTime: Date
}

// MARK: - Live Activity View

struct InferenceLiveActivityView: View {
    let context: ActivityViewContext<InferenceLiveActivityAttributes>

    var body: some View {
        let state = context.state
        let attributes = context.attributes

        VStack(spacing: 0) {
            // Header
            HStack {
                Image(systemName: state.isGenerating ? "cpu.fill" : "cpu")
                    .foregroundColor(state.isGenerating ? .green : .gray)
                    .symbolEffect(.pulse, options: .repeating, value: state.isGenerating)

                VStack(alignment: .leading, spacing: 2) {
                    Text("JARVIS Inference")
                        .font(.headline.weight(.semibold))
                    Text(state.modelName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                // Status badge
                HStack(spacing: 4) {
                    Circle()
                        .fill(state.isGenerating ? .green : (state.isComplete ? .blue : .red))
                        .frame(width: 6, height: 6)
                    Text(statusText(for: state))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 8)

            // Progress bar
            if state.contextTotal > 0 {
                VStack(spacing: 4) {
                    HStack {
                        Text("Context")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Spacer()
                        Text("\(state.contextUsed)/\(state.contextTotal)")
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.gray.opacity(0.2))
                                .frame(height: 6)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(
                                    state.isGenerating ?
                                    LinearGradient(colors: [.cyan, .teal], startPoint: .leading, endPoint: .trailing) :
                                    LinearGradient(colors: [.blue], startPoint: .leading, endPoint: .trailing)
                                )
                                .frame(width: geo.size.width * min(CGFloat(state.contextUsed) / CGFloat(max(state.contextTotal, 1)), 1.0), height: 6)
                        }
                    }
                    .frame(height: 6)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }

            // Reasoning block
            if state.showReasoning, let reasoning = state.reasoning, !reasoning.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: "brain")
                            .foregroundStyle(.orange)
                        Text("Reasoning")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.orange)
                        Spacer()
                    }

                    Text(reasoning)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(4)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.1))
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.orange.opacity(0.3), lineWidth: 1)
                )
                .padding(.horizontal, 16)
            }

            // Streaming text
            VStack(alignment: .leading, spacing: 8) {
                if state.isGenerating || state.isComplete {
                    Text(state.currentToken.isEmpty && !state.isComplete ? "Starting…" : state.currentToken)
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.primary)
                        .animation(.easeInOut(duration: 0.05), value: state.currentToken)
                        .contentTransition(.interpolate)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            // Stats bar
            HStack(spacing: 12) {
                StatPill(label: "Tokens", value: "\(state.tokensGenerated)", icon: "cpu.fill", color: .cyan)
                StatPill(label: "Speed", value: String(format: "%.1f/s", state.tokensPerSecond), icon: "speedometer", color: .teal)
                StatPill(label: "Latency", value: "\(Int(state.latencyMs))ms", icon: "timer", color: .orange)
                StatPill(label: "Prompt", value: "\(state.promptTokens)", icon: "doc.text", color: .blue)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            // Session duration
            HStack {
                Image(systemName: "clock")
                    .font(.caption2)
                    .foregroundColor(.tertiary)
                Text("Session: \(formatDuration(Date().timeIntervalSince(state.startTime)))")
                    .font(.caption2)
                    .foregroundColor(.tertiary)
                Spacer()
                if let quant = state.quantization {
                    Text(quant)
                        .font(.caption2.monospaced())
                        .foregroundColor(.tertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(UIColor.tertiarySystemBackground))
                        .cornerRadius(4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)

            // Error display
            if let error = state.errorMessage {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text(error)
                        .font(.caption2)
                        .foregroundStyle(.red)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
        }
        .activityBackgroundTint(Color(UIColor.systemBackground))
        .activitySystemActionForegroundColor(Color.accentColor)
    }

    private func statusText(for state: ContentState) -> String {
        if state.isGenerating { return "Generating" }
        if state.isComplete { return "Complete" }
        if state.errorMessage != nil { return "Error" }
        return "Ready"
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let mins = Int(seconds) / 60
        let secs = Int(seconds) % 60
        if mins > 0 { return "\(mins)m \(secs)s" }
        return "\(secs)s"
    }
}

// MARK: - Compact View (for Dynamic Island)

struct InferenceLiveActivityCompactView: View {
    let context: ActivityViewContext<InferenceLiveActivityAttributes>

    var body: some View {
        let state = context.state

        HStack(spacing: 8) {
            Image(systemName: state.isGenerating ? "cpu.fill" : "cpu")
                .foregroundStyle(state.isGenerating ? .green : .gray)
                .symbolEffect(.pulse, options: .repeating, value: state.isGenerating)

            VStack(alignment: .leading, spacing: 2) {
                Text(state.modelName)
                    .font(.caption2.weight(.semibold))
                Text("\(state.tokensGenerated) tokens • \(String(format: "%.1f", state.tokensPerSecond))/s")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if state.isGenerating {
                Text(String(format: "%.1f/s", state.tokensPerSecond))
                    .font(.caption2.monospaced())
                    .foregroundStyle(.teal)
            }
        }
    }
}

// MARK: - Minimal View (for Lock Screen)

struct InferenceLiveActivityMinimalView: View {
    let context: ActivityViewContext<InferenceLiveActivityAttributes>

    var body: some View {
        let state = context.state

        HStack(spacing: 8) {
            Image(systemName: state.isGenerating ? "cpu.fill" : "cpu")
                .foregroundStyle(state.isGenerating ? .green : .gray)
                .symbolEffect(.pulse, options: .repeating, value: state.isGenerating)

            Text("\(state.tokensGenerated)")
                .font(.system(.title3, design: .rounded).weight(.bold))

            Text("tokens")
                .font(.caption2)
                .foregroundStyle(.secondary)

            if state.isGenerating {
                Text("\(String(format: "%.1f", state.tokensPerSecond))/s")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.teal)
            }
        }
    }
}

// MARK: - Stat Pill

struct StatPill: View {
    let label: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption2)
                .foregroundStyle(color)
            Text(value)
                .font(.caption2.monospaced().weight(.semibold))
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.1))
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(color.opacity(0.3), lineWidth: 1)
        )
    }
}

// MARK: - Live Activity Manager

@MainActor
class InferenceLiveActivityManager: ObservableObject {
    static let shared = InferenceLiveActivityManager()

    private var currentActivity: Activity<InferenceLiveActivityAttributes>?

    private init() {}

    func startActivity(
        sessionId: String,
        conversationId: String?,
        modelName: String,
        modelId: String,
        quantization: String?
    ) async throws {
        let attributes = InferenceLiveActivityAttributes(
            sessionId: sessionId,
            conversationId: conversationId,
            modelName: modelName,
            modelId: modelId,
            quantization: quantization,
            startTime: Date()
        )

        let initialState = InferenceLiveActivityAttributes.ContentState(
            modelName: modelName,
            modelId: modelId,
            isGenerating: false,
            tokensGenerated: 0,
            tokensPerSecond: 0,
            currentToken: "",
            reasoning: nil,
            showReasoning: false,
            promptTokens: 0,
            totalTokens: 0,
            latencyMs: 0,
            quantization: quantization,
            contextUsed: 0,
            contextTotal: 4096,
            isComplete: false,
            errorMessage: nil,
            startTime: Date()
        )

        let activity = try await Activity<InferenceLiveActivityAttributes>.request(
            attributes: attributes,
            contentState: initialState,
            pushType: .none
        )

        currentActivity = activity
    }

    func updateActivity(
        isGenerating: Bool,
        tokensGenerated: Int,
        tokensPerSecond: Double,
        currentToken: String,
        reasoning: String? = nil,
        showReasoning: Bool = false,
        promptTokens: Int = 0,
        totalTokens: Int = 0,
        latencyMs: Double = 0,
        contextUsed: Int = 0,
        contextTotal: Int = 4096,
        isComplete: Bool = false,
        errorMessage: String? = nil
    ) async {
        guard let activity = currentActivity else { return }

        let newState = InferenceLiveActivityAttributes.ContentState(
            modelName: activity.attributes.modelName,
            modelId: activity.attributes.modelId,
            isGenerating: isGenerating,
            tokensGenerated: tokensGenerated,
            tokensPerSecond: tokensPerSecond,
            currentToken: currentToken,
            reasoning: reasoning,
            showReasoning: showReasoning,
            promptTokens: promptTokens,
            totalTokens: totalTokens,
            latencyMs: latencyMs,
            quantization: activity.attributes.quantization,
            contextUsed: contextUsed,
            contextTotal: contextTotal,
            isComplete: isComplete,
            errorMessage: errorMessage,
            startTime: activity.attributes.startTime
        )

        await activity.update(using: newState)
    }

    func endActivity(isComplete: Bool = true, errorMessage: String? = nil) async {
        guard let activity = currentActivity else { return }

        let finalState = InferenceLiveActivityAttributes.ContentState(
            modelName: activity.attributes.modelName,
            modelId: activity.attributes.modelId,
            isGenerating: false,
            tokensGenerated: activity.contentState.tokensGenerated,
            tokensPerSecond: 0,
            currentToken: errorMessage ?? (isComplete ? "Complete" : "Stopped"),
            reasoning: nil,
            showReasoning: false,
            promptTokens: activity.contentState.promptTokens,
            totalTokens: activity.contentState.tokensGenerated,
            latencyMs: 0,
            quantization: activity.attributes.quantization,
            contextUsed: activity.contentState.contextUsed,
            contextTotal: activity.contentState.contextTotal,
            isComplete: true,
            errorMessage: errorMessage,
            startTime: activity.attributes.startTime
        )

        await activity.end(using: finalState, dismissalPolicy: .after(Date().addingTimeInterval(30)))
        currentActivity = nil
    }

    func updateToken(token: String, tokensGenerated: Int, tokensPerSecond: Double, contextUsed: Int = 0, contextTotal: Int = 4096) async {
        await updateActivity(
            isGenerating: true,
            tokensGenerated: tokensGenerated,
            tokensPerSecond: tokensPerSecond,
            currentToken: token,
            showReasoning: false,
            contextUsed: contextUsed,
            contextTotal: contextTotal
        )
    }

    func updateReasoning(_ reasoning: String) async {
        await updateActivity(
            isGenerating: true,
            tokensGenerated: currentActivity?.contentState.tokensGenerated ?? 0,
            tokensPerSecond: currentActivity?.contentState.tokensPerSecond ?? 0,
            currentToken: currentActivity?.contentState.currentToken ?? "",
            reasoning: reasoning,
            showReasoning: true
        )
    }

    func complete(tokensGenerated: Int, tokensPerSecond: Double, latencyMs: Double) async {
        await endActivity(isComplete: true)
    }

    func fail(error: String) async {
        await endActivity(isComplete: false, errorMessage: error)
    }
}

// MARK: - App Intents for Live Activity Control

struct StartInferenceLiveActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Inference Live Activity"
    static var description: IntentDescription = "Start a Live Activity for JARVIS inference"

    @Parameter(title: "Model Name")
    var modelName: String

    @Parameter(title: "Model ID")
    var modelId: String

    @Parameter(title: "Quantization")
    var quantization: String?

    func perform() async throws -> some IntentResult {
        try await InferenceLiveActivityManager.shared.startActivity(
            sessionId: UUID().uuidString,
            conversationId: nil,
            modelName: modelName,
            modelId: modelId,
            quantization: quantization
        )
        return .result(dialog: "Started Live Activity for \(modelName)")
    }
}

struct EndInferenceLiveActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "End Inference Live Activity"
    static var description: IntentDescription = "End the current JARVIS Live Activity"

    func perform() async throws -> some IntentResult {
        await InferenceLiveActivityManager.shared.endActivity()
        return .result(dialog: "Ended Live Activity")
    }
}

struct UpdateInferenceLiveActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "Update Inference Live Activity"
    static var description: IntentDescription = "Update the Live Activity with current progress"

    @Parameter(title: "Tokens Generated")
    var tokensGenerated: Int

    @Parameter(title: "Tokens Per Second")
    var tokensPerSecond: Double

    @Parameter(title: "Current Token")
    var currentToken: String

    @Parameter(title: "Reasoning")
    var reasoning: String?

    @Parameter(title: "Show Reasoning")
    var showReasoning: Bool

    func perform() async throws -> some IntentResult {
        await InferenceLiveActivityManager.shared.updateActivity(
            isGenerating: true,
            tokensGenerated: tokensGenerated,
            tokensPerSecond: tokensPerSecond,
            currentToken: currentToken,
            reasoning: reasoning,
            showReasoning: showReasoning ?? false
        )
        return .result(dialog: "Updated Live Activity")
    }
}
