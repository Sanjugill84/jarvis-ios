//
//  ModelStatusWidget.swift
//  JARVISApp
//
//  Widget showing current model status with quick model switching.
//

import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Widget Configuration

struct ModelStatusWidget: Widget {
    let kind: String = "ModelStatusWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: ModelStatusWidgetIntent.self, provider: ModelStatusWidgetProvider()) { entry in
            ModelStatusWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("JARVIS Model Status")
        .description("Current model, status, and quick switch")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline, .accessoryCircular])
        .contentMarginsDisabled()
    }
}

// MARK: - Widget Intent

struct ModelStatusWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Model Status Widget"
    static var description: IntentDescription = "Configure model status widget display"

    @Parameter(title: "Show Quick Switch", default: true)
    var showQuickSwitch: Bool

    @Parameter(title: "Show Performance", default: true)
    var showPerformance: Bool

    @Parameter(title: "Update Interval", default: 300)
    var updateInterval: Int
}

// MARK: - Widget Provider

struct ModelStatusWidgetProvider: AppIntentTimelineProvider {
    typealias Entry = ModelStatusWidgetEntry
    typealias Intent = ModelStatusWidgetIntent

    func placeholder(in context: Context) -> ModelStatusWidgetEntry {
        ModelStatusWidgetEntry.placeholder()
    }

    func snapshot(for configuration: ModelStatusWidgetIntent, in context: Context) async -> ModelStatusWidgetEntry {
        await ModelStatusWidgetEntry.current(configuration: configuration)
    }

    func timeline(for configuration: ModelStatusWidgetIntent, in context: Context) async -> Timeline<ModelStatusWidgetEntry> {
        let entries = await generateTimeline(configuration: configuration)
        return Timeline(entries: entries, policy: .after(Date().addingTimeInterval(TimeInterval(configuration.updateInterval))))
    }

    private func generateTimeline(configuration: ModelStatusWidgetIntent) async -> [ModelStatusWidgetEntry] {
        var entries: [ModelStatusWidgetEntry] = []
        let now = Date()

        for i in 0..<6 {
            let date = now.addingTimeInterval(TimeInterval(i * configuration.updateInterval))
            let entry = await ModelStatusWidgetEntry.current(configuration: configuration, date: date)
            entries.append(entry)
        }

        return entries
    }
}

// MARK: - Widget Entry

struct ModelStatusWidgetEntry: TimelineEntry {
    let date: Date
    let configuration: ModelStatusWidgetIntent
    let modelName: String
    let modelId: String
    let isLocal: Bool
    let isLoaded: Bool
    let isGenerating: Bool
    let tokensPerSecond: Double
    let latencyMs: Double
    let contextLength: Int
    let supportsTools: Bool
    let supportsVision: Bool
    let quantization: String?
    let recentModels: [RecentModel]
    let connectionStatus: ConnectionStatus

    enum ConnectionStatus {
        case connected
        case disconnected
        case connecting
    }

    struct RecentModel: Identifiable {
        let id: String
        let name: String
        let isLocal: Bool
        let isCurrent: Bool
    }

    static func placeholder() -> ModelStatusWidgetEntry {
        ModelStatusWidgetEntry(
            date: Date(),
            configuration: ModelStatusWidgetIntent(),
            modelName: "Qwen 3.5 1.5B",
            modelId: "qwen3.5-1.5b",
            isLocal: true,
            isLoaded: true,
            isGenerating: false,
            tokensPerSecond: 38.5,
            latencyMs: 45,
            contextLength: 4096,
            supportsTools: true,
            supportsVision: false,
            quantization: "Q4_K_M",
            recentModels: [
                RecentModel(id: "qwen3.5-1.5b", name: "Qwen 3.5 1.5B", isLocal: true, isCurrent: true),
                RecentModel(id: "llama3.2-1b", name: "Llama 3.2 1B", isLocal: true, isCurrent: false),
                RecentModel(id: "jarvis-vm", name: "JARVIS VM (Cloud)", isLocal: false, isCurrent: false)
            ],
            connectionStatus: .connected
        )
    }

    static func current(configuration: ModelStatusWidgetIntent, date: Date = Date()) async -> ModelStatusWidgetEntry {
        // In a real app, fetch from shared App Group or MCP
        let appState = await MainActor.run { AppState.shared }
        let inferenceManager = await MainActor.run { appState.inferenceManager }
        let modelManager = await MainActor.run { ModelManager.shared }

        let currentModel = await MainActor.run { appState.currentModel }
        let isLoaded = await MainActor.run { inferenceManager.isModelLoaded }
        let isGenerating = await MainActor.run { inferenceManager.isGenerating }
        let lastStats = await MainActor.run { inferenceManager.lastStats }
        let latencyMs = await MainActor.run { inferenceManager.inferenceLatencyMs }

        let modelName = currentModel?.name ?? "No Model"
        let modelId = currentModel?.id ?? "none"
        let isLocal = currentModel?.isLocal ?? false
        let contextLength = currentModel?.contextLength ?? 4096
        let supportsTools = currentModel?.supportsTools ?? false
        let supportsVision = currentModel?.supportsVision ?? false
        let runtimeInfo = await MainActor.run { inferenceManager.runtimeInfo }
        let quantization = runtimeInfo?.quantization

        let recentModels = await MainActor.run { modelManager.availableModels.prefix(5).map { model in
            RecentModel(
                id: model.id,
                name: model.name,
                isLocal: model.isLocal,
                isCurrent: model.id == currentModel?.id
            )
        }}

        let connectionStatus: ConnectionStatus = await MainActor.run { appState.isOnline ? .connected : .disconnected }

        return ModelStatusWidgetEntry(
            date: date,
            configuration: configuration,
            modelName: modelName,
            modelId: modelId,
            isLocal: isLocal,
            isLoaded: isLoaded,
            isGenerating: isGenerating,
            tokensPerSecond: lastStats?.tokensPerSecond ?? 0,
            latencyMs: latencyMs,
            contextLength: contextLength,
            supportsTools: supportsTools,
            supportsVision: supportsVision,
            quantization: quantization,
            recentModels: recentModels,
            connectionStatus: connectionStatus
        )
    }
}

// MARK: - Widget Views

struct ModelStatusWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    @Environment(\.widgetRenderingMode) var renderingMode
    var entry: ModelStatusWidgetEntry

    var body: some View {
        switch family {
        case .systemSmall:
            SmallModelStatusView(entry: entry)
        case .systemMedium:
            MediumModelStatusView(entry: entry)
        case .systemLarge:
            LargeModelStatusView(entry: entry)
        case .accessoryRectangular:
            AccessoryRectangularModelView(entry: entry)
        case .accessoryInline:
            AccessoryInlineModelView(entry: entry)
        case .accessoryCircular:
            AccessoryCircularModelView(entry: entry)
        default:
            SmallModelStatusView(entry: entry)
        }
    }
}

// MARK: - Small Widget

struct SmallModelStatusView: View {
    var entry: ModelStatusWidgetEntry

    var body: some View {
        VStack(spacing: 8) {
            // Model header
            HStack {
                Image(systemName: entry.isLocal ? "cpu.fill" : "cloud.fill")
                    .foregroundColor(entry.isLocal ? .cyan : .blue)
                Text(entry.modelName)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                StatusIndicator(isLoaded: entry.isLoaded, isGenerating: entry.isGenerating)
            }

            // Quick switch
            if entry.configuration.showQuickSwitch, !entry.recentModels.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(entry.recentModels.prefix(4)) { model in
                            ModelPill(model: model)
                        }
                    }
                }
            }

            // Performance
            if entry.configuration.showPerformance, entry.isLoaded {
                HStack(spacing: 12) {
                    MetricPill(icon: "speedometer", value: String(format: "%.1f", entry.tokensPerSecond), label: "tok/s", color: .teal)
                    MetricPill(icon: "timer", value: "\(Int(entry.latencyMs))", label: "ms", color: .orange)
                }
            }
        }
        .padding()
    }
}

struct MediumModelStatusView: View {
    var entry: ModelStatusWidgetEntry

    var body: some View {
        HStack(spacing: 16) {
            // Left: Model info
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: entry.isLocal ? "cpu.fill" : "cloud.fill")
                        .foregroundColor(entry.isLocal ? .cyan : .blue)
                        .font(.title2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.modelName)
                            .font(.headline.weight(.semibold))
                        Text(entry.modelId)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    StatusIndicator(isLoaded: entry.isLoaded, isGenerating: entry.isGenerating)
                }

                // Capabilities
                HStack(spacing: 8) {
                    CapabilityBadge(name: "Tools", enabled: entry.supportsTools)
                    CapabilityBadge(name: "Vision", enabled: entry.supportsVision)
                    if let quant = entry.quantization {
                        CapabilityBadge(name: quant, enabled: true)
                    }
                }

                // Performance
                if entry.configuration.showPerformance, entry.isLoaded {
                    HStack(spacing: 16) {
                        MetricPill(icon: "speedometer", value: String(format: "%.1f", entry.tokensPerSecond), label: "tok/s", color: .teal)
                        MetricPill(icon: "timer", value: "\(Int(entry.latencyMs))", label: "ms", color: .orange)
                        MetricPill(icon: "doc.text", value: "\(entry.contextLength)", label: "ctx", color: .blue)
                    }
                }

                // Quick switch
                if entry.configuration.showQuickSwitch {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(entry.recentModels) { model in
                                ModelPill(model: model)
                            }
                        }
                    }
                }
            }

            Spacer()

            // Right: Connection status
            VStack(alignment: .trailing, spacing: 12) {
                VStack(alignment: .trailing, spacing: 4) {
                    Label(entry.connectionStatus == .connected ? "Connected" : "Disconnected",
                          systemImage: entry.connectionStatus == .connected ? "wifi" : "wifi.slash")
                        .font(.caption)
                        .foregroundColor(entry.connectionStatus == .connected ? .green : .red)

                    Text("JARVIS VM")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }

                // Model type
                VStack(alignment: .trailing, spacing: 2) {
                    Text(entry.isLocal ? "Local (On-Device)" : "Remote (Cloud)")
                        .font(.caption.weight(.medium))
                    Text(entry.isLocal ? "Metal GPU" : "Tailscale")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            .frame(width: 120)
        }
        .padding()
    }
}

struct LargeModelStatusView: View {
    var entry: ModelStatusWidgetEntry

    var body: some View {
        VStack(spacing: 16) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("JARVIS")
                        .font(.title.weight(.bold))
                    Text(entry.modelName)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                Spacer()

                StatusIndicator(isLoaded: entry.isLoaded, isGenerating: entry.isGenerating, large: true)
            }

            // Main stats
            HStack(spacing: 16) {
                StatBox(title: "Speed", value: String(format: "%.1f", entry.tokensPerSecond), unit: "tok/s", color: .teal, icon: "speedometer")
                StatBox(title: "Latency", value: "\(Int(entry.latencyMs))", unit: "ms", color: .orange, icon: "timer")
                StatBox(title: "Context", value: "\(entry.contextLength)", unit: "tokens", color: .blue, icon: "doc.text")
                StatBox(title: "Status", value: entry.isGenerating ? "Active" : (entry.isLoaded ? "Ready" : "Idle"), unit: "", color: entry.isGenerating ? .green : (entry.isLoaded ? .cyan : .gray), icon: "cpu")
            }

            // Quick switch carousel
            if entry.configuration.showQuickSwitch {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Quick Switch")
                        .font(.caption.weight(.medium))
                        .foregroundColor(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(entry.recentModels) { model in
                                LargeModelPill(model: model)
                            }
                        }
                    }
                }
            }

            // Capabilities & connection
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Label(entry.connectionStatus == .connected ? "JARVIS VM Connected" : "JARVIS VM Disconnected",
                          systemImage: entry.connectionStatus == .connected ? "server.rack" : "server.rack.slash")
                        .font(.caption2)
                        .foregroundColor(entry.connectionStatus == .connected ? .green : .red)
                    Label(entry.isLocal ? "Metal GPU Active" : "Tailscale Bridge",
                          systemImage: entry.isLocal ? "gpu" : "link")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Text("Updated: \(Date(), formatter: relativeFormatter)")
                    .font(.caption2)
                    .foregroundColor(.tertiary)
            }
        }
        .padding()
    }
}

// MARK: - Accessory Views

struct AccessoryRectangularModelView: View {
    var entry: ModelStatusWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: entry.isLocal ? "cpu.fill" : "cloud.fill")
                    .foregroundColor(entry.isLocal ? .green : .blue)
                Text(entry.modelName)
                    .font(.headline)
                Spacer()
            }

            HStack {
                Label(String(format: "%.1f", entry.tokensPerSecond), systemImage: "speedometer")
                Label("\(Int(entry.latencyMs))ms", systemImage: "timer")
            }
            .font(.caption)
        }
    }
}

struct AccessoryInlineModelView: View {
    var entry: ModelStatusWidgetEntry

    var body: some View {
        Label {
            Text("\(entry.modelName): \(String(format: "%.1f", entry.tokensPerSecond)) tok/s")
        } icon: {
            Image(systemName: entry.isLocal ? "cpu.fill" : "cloud.fill")
                .foregroundColor(entry.isLocal ? .green : .blue)
        }
    }
}

struct AccessoryCircularModelView: View {
    var entry: ModelStatusWidgetEntry

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.gray.opacity(0.3), lineWidth: 4)

            Circle()
                .trim(from: 0, to: min(entry.tokensPerSecond / 100, 1.0))
                .stroke(entry.isGenerating ? Color.green : Color.cyan, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))

            VStack(spacing: 2) {
                Text("\(Int(entry.tokensPerSecond))")
                    .font(.title3.bold())
                Text("tok/s")
                    .font(.caption2)
            }
        }
    }
}

// MARK: - Helper Views

struct StatusIndicator: View {
    let isLoaded: Bool
    let isGenerating: Bool
    var large: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(statusColor)
                .frame(width: large ? 10 : 6, height: large ? 10 : 6)
                .symbolEffect(.pulse, options: .repeating, value: isGenerating)
            Text(statusText)
                .font(large ? .caption : .caption2)
                .foregroundColor(statusColor)
        }
        .padding(.horizontal, large ? 10 : 6)
        .padding(.vertical, large ? 6 : 3)
        .background(statusColor.opacity(0.1))
        .cornerRadius(large ? 8 : 6)
    }

    var statusColor: Color {
        if isGenerating { return .green }
        if isLoaded { return .cyan }
        return .red
    }

    var statusText: String {
        if isGenerating { return "Generating" }
        if isLoaded { return "Ready" }
        return "Not Loaded"
    }
}

struct ModelPill: View {
    let model: ModelStatusWidgetEntry.RecentModel

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: model.isLocal ? "cpu.fill" : "cloud.fill")
                .font(.caption2)
                .foregroundColor(model.isLocal ? .cyan : .blue)
            Text(model.name)
                .font(.caption2.weight(.medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(model.isCurrent ? Color.cyan.opacity(0.2) : Color(UIColor.tertiarySystemBackground))
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(model.isCurrent ? Color.cyan : Color.clear, lineWidth: 1)
        )
    }
}

struct LargeModelPill: View {
    let model: ModelStatusWidgetEntry.RecentModel

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: model.isLocal ? "cpu.fill" : "cloud.fill")
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(model.isLocal ? .cyan : .blue)
            Text(model.name)
                .font(.caption.weight(.medium))
                .lineLimit(1)
            if model.isCurrent {
                Text("ACTIVE")
                    .font(.caption2.weight(.bold))
                    .foregroundColor(.green)
            }
        }
        .frame(width: 80)
        .padding(.vertical, 12)
        .background(model.isCurrent ? Color.cyan.opacity(0.15) : Color(UIColor.tertiarySystemBackground))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(model.isCurrent ? Color.cyan : Color.clear, lineWidth: 2)
        )
    }
}

struct MetricPill: View {
    let icon: String
    let value: String
    let label: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption2)
                .foregroundColor(color)
            Text(value)
                .font(.caption.weight(.bold).monospaced())
            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.1))
        .cornerRadius(6)
    }
}

struct CapabilityBadge: View {
    let name: String
    let enabled: Bool

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: enabled ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.caption2)
                .foregroundColor(enabled ? .green : .red)
            Text(name)
                .font(.caption2)
                .foregroundColor(enabled ? .primary : .secondary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background((enabled ? Color.green : Color.red).opacity(0.1))
        .cornerRadius(4)
    }
}

struct StatBox: View {
    let title: String
    let value: String
    let unit: String
    let color: Color
    let icon: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)
            Text(value)
                .font(.title.bold())
            if !unit.isEmpty {
                Text(unit)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color(UIColor.tertiarySystemBackground))
        .cornerRadius(12)
    }
}

private let relativeFormatter: RelativeDateTimeFormatter = {
    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .abbreviated
    return formatter
}()
