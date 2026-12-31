//
//  GetModelStatusIntent.swift
//  JARVISApp
//
//  Get current model info intent.
//

import Foundation
import AppIntents

@available(iOS 16.0, *)
@preconcurrency
struct GetModelStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Get JARVIS Model Status"
    static let description = IntentDescription(
        "Get detailed information about the currently loaded model including performance stats.",
        categoryName: "Models",
        searchKeywords: ["status", "model", "info", "current", "loaded"]
    )

    @Parameter(title: "Include Performance", description: "Include runtime performance metrics", default: true)
    var includePerformance: Bool

    @Parameter(title: "Include Capabilities", description: "Include model capabilities (tools, vision)", default: true)
    var includeCapabilities: Bool

    public init() {}

    public init(includePerformance: Bool = true, includeCapabilities: Bool = true) {
        self.includePerformance = includePerformance
        self.includeCapabilities = includeCapabilities
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let appState = await MainActor.run { AppState.shared }
        let inferenceManager = await MainActor.run { appState.inferenceManager }
        let modelManager = await MainActor.run { ModelManager.shared }

        guard let model = await MainActor.run ({ appState.currentModel }) else {
            throw IntentError("No model currently selected")
        }

        let isLoaded = await MainActor.run ({ inferenceManager.isModelLoaded })
        let isLoading = await MainActor.run ({ inferenceManager.isLoading })
        let isGenerating = await MainActor.run ({ inferenceManager.isGenerating })
        let runtimeInfo = await MainActor.run ({ inferenceManager.runtimeInfo })
        let lastStats = await MainActor.run ({ inferenceManager.lastStats })
        let latencyMs = await MainActor.run ({ inferenceManager.inferenceLatencyMs })

        var output = """
        Current Model: \(model.name)
        ID: \(model.id)
        Format: \(model.format.rawValue.uppercased())
        Type: \(model.isLocal ? "Local (On-Device)" : "Remote (Cloud)")
        Size: \(String(format: "%.1f", model.sizeMB)) MB
        Context Length: \(model.contextLength) tokens
        Status: \(isLoading ? "Loading…" : (isLoaded ? "Loaded ✓" : "Not Loaded"))
        """

        if isGenerating {
            output += "\nCurrently: Generating response…"
        }

        if includeCapabilities {
            output += """
            
            Capabilities:
            • Tools: \(model.supportsTools ? "Yes ✓" : "No")
            • Vision: \(model.supportsVision ? "Yes ✓" : "No")
            """
            if let runtime = runtimeInfo {
                output += """
                • Architecture: \(runtime.architecture)
                • Quantization: \(runtime.quantization)
                • Context (trained): \(runtime.contextTrain)
                """
            }
        }

        if includePerformance, let stats = lastStats {
            output += """
            
            Performance (Last Generation):
            • Tokens Generated: \(stats.generatedTokens)
            • Prompt Tokens: \(stats.promptTokens)
            • Prefill: \(String(format: "%.2f", stats.prefillSeconds))s
            • Decode: \(String(format: "%.2f", stats.decodeSeconds))s
            • Latency: \(String(format: "%.0f", latencyMs)) ms
            """
            if stats.tokensPerSecond > 0 {
                output += "• Speed: \(String(format: "%.1f", stats.tokensPerSecond)) tok/s"
            }
        }

        if let runtime = runtimeInfo, includePerformance {
            output += """
            
            Runtime Info:
            • Model Path: \(runtime.path)
            • Context Length: \(runtime.contextLength)
            • Embedding Dim: \(runtime.embeddingDim)
            • Layers: \(runtime.layerCount)
            • Heads: \(runtime.headCount)
            • VRAM: \(String(format: "%.1f", Double(runtime.vramBytes) / 1_073_741_824)) GB
            """
        }

        return .result(
            value: output,
            dialog: "Model: \(model.name). \(isLoaded ? "Loaded and ready." : "Not loaded.")",
            view: ModelStatusView(
                model: model,
                isLoaded: isLoaded,
                isLoading: isLoading,
                isGenerating: isGenerating,
                runtimeInfo: runtimeInfo,
                lastStats: lastStats,
                latencyMs: latencyMs,
                includePerformance: includePerformance,
                includeCapabilities: includeCapabilities
            )
        )
    }
}

/// View for model status
@available(iOS 16.0, *)
struct ModelStatusView: View {
    let model: ModelInfo
    let isLoaded: Bool
    let isLoading: Bool
    let isGenerating: Bool
    let runtimeInfo: LoadedModelSummary?
    let lastStats: GenerationStats?
    let latencyMs: Double
    let includePerformance: Bool
    let includeCapabilities: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                Image(systemName: model.isLocal ? "cpu.fill" : "cloud.fill")
                    .foregroundColor(model.isLocal ? .cyan : .blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.name)
                        .font(.headline)
                    Text(model.id)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                StatusBadge(isLoaded: isLoaded, isLoading: isLoading, isGenerating: isGenerating)
            }

            // Basic info
            VStack(alignment: .leading, spacing: 8) {
                InfoRow(label: "Format", value: model.format.rawValue.uppercased())
                InfoRow(label: "Type", value: model.isLocal ? "Local (On-Device)" : "Remote (Cloud)")
                if model.isLocal {
                    InfoRow(label: "Size", value: String(format: "%.1f MB", model.sizeMB))
                }
                InfoRow(label: "Context", value: "\(model.contextLength) tokens")
            }

            // Capabilities
            if includeCapabilities {
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    Text("Capabilities")
                        .font(.caption.weight(.medium))
                        .foregroundColor(.secondary)
                    HStack(spacing: 16) {
                        CapabilityBadge(name: "Tools", enabled: model.supportsTools)
                        CapabilityBadge(name: "Vision", enabled: model.supportsVision)
                        if let runtime = runtimeInfo {
                            CapabilityBadge(name: "Thinking", enabled: runtime.isQwen35)
                        }
                    }
                }
            }

            // Performance
            if includePerformance, let stats = lastStats {
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    Text("Last Generation")
                        .font(.caption.weight(.medium))
                        .foregroundColor(.secondary)
                    HStack(spacing: 16) {
                        PerfMetric(label: "Tokens", value: "\(stats.generatedTokens)", color: .cyan)
                        PerfMetric(label: "Speed", value: String(format: "%.1f", stats.tokensPerSecond), unit: "tok/s", color: .teal)
                        PerfMetric(label: "Latency", value: String(format: "%.0f", latencyMs), unit: "ms", color: .orange)
                    }
                }
            }

            // Runtime details
            if includePerformance, let runtime = runtimeInfo {
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    Text("Runtime")
                        .font(.caption.weight(.medium))
                        .foregroundColor(.secondary)
                    HStack(spacing: 16) {
                        PerfMetric(label: "Layers", value: "\(runtime.layerCount)", color: .blue)
                        PerfMetric(label: "Heads", value: "\(runtime.headCount)", color: .purple)
                        PerfMetric(label: "VRAM", value: String(format: "%.1f", Double(runtime.vramBytes) / 1_073_741_824), unit: "GB", color: .green)
                    }
                }
            }
        }
        .padding()
    }
}

@available(iOS 16.0, *)
struct StatusBadge: View {
    let isLoaded: Bool
    let isLoading: Bool
    let isGenerating: Bool

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)
            Text(statusText)
                .font(.caption.weight(.medium))
                .foregroundColor(statusColor)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(statusColor.opacity(0.1))
        .cornerRadius(8)
    }

    var statusColor: Color {
        if isLoading { return .orange }
        if isGenerating { return .green }
        if isLoaded { return .green }
        return .red
    }

    var statusText: String {
        if isLoading { return "Loading" }
        if isGenerating { return "Generating" }
        if isLoaded { return "Ready" }
        return "Not Loaded"
    }
}

@available(iOS 16.0, *)
struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.caption.monospaced())
        }
    }
}

@available(iOS 16.0, *)
struct CapabilityBadge: View {
    let name: String
    let enabled: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: enabled ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundColor(enabled ? .green : .red)
                .font(.caption)
            Text(name)
                .font(.caption)
                .foregroundColor(enabled ? .primary : .secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background((enabled ? Color.green : Color.red).opacity(0.1))
        .cornerRadius(6)
    }
}

@available(iOS 16.0, *)
struct PerfMetric: View {
    let label: String
    let value: String
    var unit: String = ""
    let color: Color

    var body: some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
            HStack(spacing: 2) {
                Text(value)
                    .font(.title3.weight(.bold).monospaced())
                    .foregroundColor(color)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(color.opacity(0.1))
        .cornerRadius(8)
    }
}
