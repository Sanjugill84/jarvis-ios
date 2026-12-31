//
//  JARVISLiveActivity.swift
//  JARVISApp
//
//  Live Activity for JARVIS - shows real-time inference progress
//

import ActivityKit
import SwiftUI
import AppIntents

// MARK: - Live Activity Attributes

struct JARVISLiveActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var modelName: String
        var isGenerating: Bool
        var tokensGenerated: Int
        var tokensPerSecond: Double
        var currentToken: String
        var reasoning: String?
        var showReasoning: Bool
        var promptTokens: Int
        var totalTokens: Int
        var latencyMs: Double
        var modelName: String
        var quantization: String
        var isComplete: Bool
        var errorMessage: String?
    }
    
    let sessionId: String
    let modelName: String
    let quantization: String
    let startTime: Date
}

// MARK: - Live Activity View

struct JARVISLiveActivityView: View {
    let context: ActivityViewContext<JARVISLiveActivityAttributes>
    
    var body: some View {
        let state = context.state
        
        VStack(spacing: 0) {
            // Header
            HStack {
                Image(systemName: state.isGenerating ? "cpu.fill" : "cpu")
                    .foregroundColor(state.isGenerating ? .green : .gray)
                    .symbolEffect(.pulse, options: .repeating, value: state.isGenerating)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("JARVIS")
                        .font(.headline.weight(.semibold))
                    Text(state.modelName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                // Status badge
                HStack(spacing: 4) {
                    Circle()
                        .fill(state.isGenerating ? .green : .red)
                        .frame(width: 6, height: 6)
                    Text(state.isGenerating ? "Generating" : state.isComplete ? "Complete" : "Ready")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 8)
            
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
                        .lineLimit(3)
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
            
            // Main content - streaming text
            VStack(alignment: .leading, spacing: 8) {
                if state.isGenerating || state.isComplete {
                    Text(state.currentToken.isEmpty && !state.isComplete ? "Starting..." : state.currentToken)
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
            HStack(spacing: 16) {
                StatPill(label: "Tokens", value: "\(state.tokensGenerated)", icon: "cpu.fill", color: .cyan)
                StatPill(label: "Speed", value: String(format: "%.1f/s", state.tokensPerSecond), icon: "speedometer", color: .teal)
                StatPill(label: "Latency", value: "\(Int(state.latencyMs))ms", icon: "timer", color: .orange)
                StatPill(label: "Prompt", value: "\(state.promptTokens)", icon: "doc.text", color: .blue)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            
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
}

// MARK: - Compact View (for Dynamic Island)

struct JARVISLiveActivityCompactView: View {
    let context: ActivityViewContext<JARVISLiveActivityAttributes>
    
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

struct JARVISLiveActivityMinimalView: View {
    let context: ActivityViewContext<JARVISLiveActivityAttributes>
    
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
class JARVISLiveActivityManager: ObservableObject {
    static let shared = JARVISLiveActivityManager()
    
    private var currentActivity: Activity<JARVISLiveActivityAttributes>?
    
    private init() {}
    
    func startActivity(
        sessionId: String,
        modelName: String,
        quantization: String
    ) async throws {
        let attributes = JARVISLiveActivityAttributes(
            sessionId: UUID().uuidString,
            modelName: modelName,
            quantization: quantization,
            startTime: Date()
        )
        
        let initialState = JARVISLiveActivityAttributes.ContentState(
            modelName: modelName,
            isGenerating: false,
            tokensGenerated: 0,
            tokensPerSecond: 0,
            currentToken: "",
            reasoning: nil,
            showReasoning: false,
            promptTokens: 0,
            totalTokens: 0,
            latencyMs: 0,
            modelName: modelName,
            quantization: quantization,
            isComplete: false,
            errorMessage: nil
        )
        
        let activity = try await Activity<JARVISLiveActivityAttributes>.request(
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
        isComplete: Bool = false,
        errorMessage: String? = nil
    ) async {
        guard let activity = currentActivity else { return }
        
        let newState = JARVISLiveActivityAttributes.ContentState(
            modelName: activity.attributes.modelName,
            isGenerating: isGenerating,
            tokensGenerated: tokensGenerated,
            tokensPerSecond: tokensPerSecond,
            currentToken: currentToken,
            reasoning: reasoning,
            showReasoning: showReasoning,
            promptTokens: promptTokens,
            totalTokens: totalTokens,
            latencyMs: latencyMs,
            modelName: activity.attributes.modelName,
            quantization: activity.attributes.quantization,
            isComplete: isComplete,
            errorMessage: errorMessage
        )
        
        await activity.update(using: newState)
    }
    
    func endActivity(isComplete: Bool = true, errorMessage: String? = nil) async {
        guard let activity = currentActivity else { return }
        
        let finalState = JARVISLiveActivityAttributes.ContentState(
            modelName: activity.attributes.modelName,
            isGenerating: false,
            tokensGenerated: activity.contentState.tokensGenerated,
            tokensPerSecond: 0,
            currentToken: errorMessage ?? (isComplete ? "Complete" : "Stopped"),
            reasoning: nil,
            showReasoning: false,
            promptTokens: activity.contentState.promptTokens,
            totalTokens: activity.contentState.tokensGenerated,
            latencyMs: 0,
            modelName: activity.attributes.modelName,
            quantization: activity.attributes.quantization,
            isComplete: true,
            errorMessage: errorMessage
        )
        
        await activity.end(using: finalState, dismissalPolicy: .immediate)
        currentActivity = nil
    }
    
    func updateToken(token: String, tokensGenerated: Int, tokensPerSecond: Double) async {
        await updateActivity(
            isGenerating: true,
            tokensGenerated: tokensGenerated,
            tokensPerSecond: tokensPerSecond,
            currentToken: token,
            showReasoning: false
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

// MARK: - App Intent for Live Activity Control

struct StartJARVISLiveActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "Start JARVIS Live Activity"
    static var description: IntentDescription = "Start a Live Activity for JARVIS inference"
    
    @Parameter(title: "Model Name")
    var modelName: String
    
    @Parameter(title: "Quantization")
    var quantization: String
    
    func perform() async throws -> some IntentResult {
        try await JARVISLiveActivityManager.shared.startActivity(
            sessionId: UUID().uuidString,
            modelName: modelName,
            quantization: quantization
        )
        return .result(dialog: "Started Live Activity for \(modelName)")
    }
}

struct EndJARVISLiveActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "End JARVIS Live Activity"
    static var description: IntentDescription = "End the current JARVIS Live Activity"
    
    func perform() async throws -> some IntentResult {
        await JARVISLiveActivityManager.shared.endActivity()
        return .result(dialog: "Ended Live Activity")
    }
}

struct UpdateJARVISLiveActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "Update JARVIS Live Activity"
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
        await JARVISLiveActivityManager.shared.updateActivity(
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