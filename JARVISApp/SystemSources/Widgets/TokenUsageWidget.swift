//
//  TokenUsageWidget.swift
//  JARVISApp
//
//  Widget showing live token usage, tokens per second, and latency.
//

import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Widget Configuration

struct TokenUsageWidget: Widget {
    let kind: String = "TokenUsageWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: TokenUsageWidgetIntent.self, provider: TokenUsageWidgetProvider()) { entry in
            TokenUsageWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("JARVIS Token Usage")
        .description("Live tok/s, tokens generated, latency")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

// MARK: - Widget Intent

struct TokenUsageWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Token Usage Widget"
    static var description: IntentDescription = "Configure token usage widget display"

    @Parameter(title: "Show History", default: true)
    var showHistory: Bool

    @Parameter(title: "Show Model Info", default: true)
    var showModelInfo: Bool

    @Parameter(title: "Update Interval", default: 30)
    var updateInterval: Int
}

// MARK: - Widget Provider

struct TokenUsageWidgetProvider: AppIntentTimelineProvider {
    typealias Entry = TokenUsageWidgetEntry
    typealias Intent = TokenUsageWidgetIntent

    func placeholder(in context: Context) -> TokenUsageWidgetEntry {
        TokenUsageWidgetEntry.placeholder()
    }

    func snapshot(for configuration: TokenUsageWidgetIntent, in context: Context) async -> TokenUsageWidgetEntry {
        await TokenUsageWidgetEntry.current(configuration: configuration)
    }

    func timeline(for configuration: TokenUsageWidgetIntent, in context: Context) async -> Timeline<TokenUsageWidgetEntry> {
        let entries = await generateTimeline(configuration: configuration)
        return Timeline(entries: entries, policy: .after(Date().addingTimeInterval(TimeInterval(configuration.updateInterval))))
    }

    private func generateTimeline(configuration: TokenUsageWidgetIntent) async -> [TokenUsageWidgetEntry] {
        var entries: [TokenUsageWidgetEntry] = []
        let now = Date()

        // Generate entries for the next hour at update interval
        for i in 0..<12 {
            let date = now.addingTimeInterval(TimeInterval(i * configuration.updateInterval))
            let entry = await TokenUsageWidgetEntry.current(configuration: configuration, date: date)
            entries.append(entry)
        }

        return entries
    }
}

// MARK: - Widget Entry

struct TokenUsageWidgetEntry: TimelineEntry {
    let date: Date
    let configuration: TokenUsageWidgetIntent
    let tokensGenerated: Int
    let tokensPerSecond: Double
    let latencyMs: Double
    let promptTokens: Int
    let modelName: String
    let isGenerating: Bool
    let isModelLoaded: Bool
    let history: [HistoryPoint]
    let sessionStart: Date?

    struct HistoryPoint: Identifiable {
        let id = UUID()
        let timestamp: Date
        let tokensPerSecond: Double
        let latencyMs: Double
    }

    static func placeholder() -> TokenUsageWidgetEntry {
        let now = Date()
        return TokenUsageWidgetEntry(
            date: now,
            configuration: TokenUsageWidgetIntent(),
            tokensGenerated: 1250,
            tokensPerSecond: 38.5,
            latencyMs: 45,
            promptTokens: 150,
            modelName: "Qwen 3.5 1.5B",
            isGenerating: true,
            isModelLoaded: true,
            history: generateSampleHistory(),
            sessionStart: now.addingTimeInterval(-300)
        )
    }

    static func current(configuration: TokenUsageWidgetIntent, date: Date = Date()) async -> TokenUsageWidgetEntry {
        let appState = await MainActor.run { AppState.shared }
        let inferenceManager = await MainActor.run { appState.inferenceManager }

        let isLoaded = await MainActor.run { inferenceManager.isModelLoaded }
        let isGenerating = await MainActor.run { inferenceManager.isGenerating }
        let lastStats = await MainActor.run { inferenceManager.lastStats }
        let latencyMs = await MainActor.run { inferenceManager.inferenceLatencyMs }
        let modelName = await MainActor.run { appState.currentModel?.name ?? "No Model" }

        let tokensGenerated = lastStats?.generatedTokens ?? 0
        let tokensPerSecond = lastStats?.tokensPerSecond ?? 0
        let promptTokens = lastStats?.promptTokens ?? 0

        // Get history from shared storage
        let history = await getHistory()

        return TokenUsageWidgetEntry(
            date: date,
            configuration: configuration,
            tokensGenerated: tokensGenerated,
            tokensPerSecond: tokensPerSecond,
            latencyMs: latencyMs,
            promptTokens: promptTokens,
            modelName: modelName,
            isGenerating: isGenerating,
            isModelLoaded: isLoaded,
            history: history,
            sessionStart: isGenerating ? date.addingTimeInterval(-60) : nil
        )
    }

    private static func getHistory() async -> [HistoryPoint] {
        // In a real app, fetch from shared App Group
        return generateSampleHistory()
    }

    private static func generateSampleHistory() -> [HistoryPoint] {
        let now = Date()
        return (0..<20).map { i in
            HistoryPoint(
                timestamp: now.addingTimeInterval(-Double(20 - i) * 5),
                tokensPerSecond: Double.random(in: 30...45),
                latencyMs: Double.random(in: 35...55)
            )
        }
    }
}

// MARK: - Widget Views

struct TokenUsageWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    var entry: TokenUsageWidgetEntry

    var body: some View {
        switch family {
        case .systemSmall:
            SmallTokenUsageView(entry: entry)
        case .systemMedium:
            MediumTokenUsageView(entry: entry)
        case .systemLarge:
            LargeTokenUsageView(entry: entry)
        default:
            SmallTokenUsageView(entry: entry)
        }
    }
}

struct SmallTokenUsageView: View {
    var entry: TokenUsageWidgetEntry

    var body: some View {
        VStack(spacing: 8) {
            // Header
            HStack {
                Image(systemName: entry.isGenerating ? "cpu.fill" : "cpu")
                    .foregroundColor(entry.isGenerating ? .green : .gray)
                    .symbolEffect(.pulse, options: .repeating, value: entry.isGenerating)
                Text("Token Usage")
                    .font(.caption.weight(.semibold))
                Spacer()
            }

            // Main metrics
            VStack(spacing: 6) {
                HStack(spacing: 12) {
                    MetricColumn(icon: "cpu", value: "\(entry.tokensGenerated)", label: "Generated", color: .cyan)
                    MetricColumn(icon: "speedometer", value: String(format: "%.1f", entry.tokensPerSecond), label: "tok/s", color: .teal)
                }

                HStack(spacing: 12) {
                    MetricColumn(icon: "timer", value: "\(Int(entry.latencyMs))", label: "Latency (ms)", color: .orange)
                    MetricColumn(icon: "doc.text", value: "\(entry.promptTokens)", label: "Prompt", color: .blue)
                }
            }

            // Mini chart
            if entry.configuration.showHistory, !entry.history.isEmpty {
                TokenChartView(points: entry.history)
                    .frame(height: 40)
            }
        }
        .padding()
    }
}

struct MediumTokenUsageView: View {
    var entry: TokenUsageWidgetEntry

    var body: some View {
        HStack(spacing: 16) {
            // Left: Current stats
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Image(systemName: entry.isGenerating ? "cpu.fill" : "cpu")
                        .foregroundColor(entry.isGenerating ? .green : .gray)
                        .symbolEffect(.pulse, options: .repeating, value: entry.isGenerating)
                    Text("Token Usage")
                        .font(.headline.weight(.semibold))
                    Spacer()
                }

                // Big numbers
                VStack(spacing: 12) {
                    LargeMetricRow(
                        icon: "cpu",
                        value: "\(entry.tokensGenerated)",
                        label: "Tokens Generated",
                        color: .cyan,
                        trend: entry.isGenerating ? .up : .neutral
                    )

                    LargeMetricRow(
                        icon: "speedometer",
                        value: String(format: "%.1f", entry.tokensPerSecond),
                        label: "Tokens/Second",
                        color: .teal,
                        trend: .neutral
                    )

                    LargeMetricRow(
                        icon: "timer",
                        value: "\(Int(entry.latencyMs)) ms",
                        label: "Latency",
                        color: .orange,
                        trend: .down
                    )
                }
            }

            Spacer()

            // Right: Chart & model info
            VStack(alignment: .trailing, spacing: 16) {
                // Model info
                if entry.configuration.showModelInfo {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(entry.modelName)
                            .font(.subheadline.weight(.medium))
                        HStack {
                            Circle()
                                .fill(entry.isModelLoaded ? .green : .red)
                                .frame(width: 6, height: 6)
                            Text(entry.isGenerating ? "Generating…" : (entry.isModelLoaded ? "Ready" : "Not Loaded"))
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .frame(width: 130)
                }

                // Chart
                if entry.configuration.showHistory, !entry.history.isEmpty {
                    VStack(alignment: .trailing, spacing: 8) {
                        TokenChartView(points: entry.history)
                            .frame(width: 130, height: 80)

                        // Session info
                        if let start = entry.sessionStart {
                            Text("Session: \(formatDuration(Date().timeIntervalSince(start)))")
                                .font(.caption2)
                                .foregroundColor(.tertiary)
                        }
                    }
                }

                // Quick actions
                HStack(spacing: 8) {
                    WidgetActionButton(icon: "chart.line.uptrend.xyaxis", label: "Details", color: .blue)
                    WidgetActionButton(icon: "speedometer", label: "Benchmark", color: .green)
                }
            }
        }
        .padding()
    }
}

struct LargeTokenUsageView: View {
    var entry: TokenUsageWidgetEntry

    var body: some View {
        VStack(spacing: 16) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Token Usage")
                        .font(.title.weight(.bold))
                    Text(entry.modelName)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                Spacer()
                HStack(spacing: 16) {
                    StatusBadge(isGenerating: entry.isGenerating, isLoaded: entry.isModelLoaded)
                }
            }

            // Main stats grid
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                LargeStatCard(
                    title: "Generated",
                    value: "\(entry.tokensGenerated)",
                    icon: "cpu",
                    color: .cyan,
                    subtitle: "tokens"
                )
                LargeStatCard(
                    title: "Speed",
                    value: String(format: "%.1f", entry.tokensPerSecond),
                    icon: "speedometer",
                    color: .teal,
                    subtitle: "tok/s"
                )
                LargeStatCard(
                    title: "Latency",
                    value: "\(Int(entry.latencyMs))",
                    icon: "timer",
                    color: .orange,
                    subtitle: "ms"
                )
                LargeStatCard(
                    title: "Prompt",
                    value: "\(entry.promptTokens)",
                    icon: "doc.text",
                    color: .blue,
                    subtitle: "tokens"
                )
            }

            // History chart
            if entry.configuration.showHistory, !entry.history.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Recent Performance")
                            .font(.caption.weight(.medium))
                            .foregroundColor(.secondary)
                        Spacer()
                        if let start = entry.sessionStart {
                            Text("Session: \(formatDuration(Date().timeIntervalSince(start)))")
                                .font(.caption2)
                                .foregroundColor(.tertiary)
                        }
                    }
                    TokenChartView(points: entry.history)
                        .frame(height: 100)
                }
                .padding()
                .background(Color(UIColor.tertiarySystemBackground))
                .cornerRadius(12)
            }

            // Model details
            if entry.configuration.showModelInfo {
                HStack(spacing: 24) {
                    DetailItem(label: "Status", value: entry.isGenerating ? "Generating" : (entry.isModelLoaded ? "Loaded" : "Idle"), color: entry.isGenerating ? .green : (entry.isModelLoaded ? .cyan : .gray))
                    DetailItem(label: "Context", value: "\(entry.promptTokens + entry.tokensGenerated)/4096", color: .blue)
                    DetailItem(label: "Efficiency", value: String(format: "%.1f%%", entry.tokensPerSecond > 0 ? (entry.tokensPerSecond / 50) * 100 : 0), color: .purple)
                    Spacer()
                }
            }
        }
        .padding()
    }
}

// MARK: - Helper Views

struct MetricColumn: View {
    let icon: String
    let value: String
    let label: String
    let color: Color

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption2)
                    .foregroundColor(color)
                Text(value)
                    .font(.title3.weight(.bold).monospaced())
                    .foregroundColor(color)
            }
            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct LargeMetricRow: View {
    let icon: String
    let value: String
    let label: String
    let color: Color
    let trend: Trend

    enum Trend { case up, down, neutral }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.title2.weight(.bold).monospaced())
                Text(label)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            if trend != .neutral {
                Image(systemName: trend == .up ? "arrow.up.right" : "arrow.down.right")
                    .font(.caption)
                    .foregroundColor(trend == .up ? .green : .red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct LargeStatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color
    let subtitle: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)
            Text(value)
                .font(.title.bold().monospaced())
            Text(subtitle)
                .font(.caption2)
                .foregroundColor(.secondary)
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

struct DetailItem: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text(value)
                .font(.caption.weight(.medium))
                .foregroundColor(color)
        }
    }
}

struct StatusBadge: View {
    let isGenerating: Bool
    let isLoaded: Bool

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(isGenerating ? .green : (isLoaded ? .cyan : .red))
                .frame(width: 8, height: 8)
                .symbolEffect(.pulse, options: .repeating, value: isGenerating)
            Text(isGenerating ? "Active" : (isLoaded ? "Ready" : "Idle"))
                .font(.caption.weight(.medium))
                .foregroundColor(isGenerating ? .green : (isLoaded ? .cyan : .red))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background((isGenerating ? Color.green : (isLoaded ? Color.cyan : Color.red)).opacity(0.1))
        .cornerRadius(6)
    }
}

struct TokenChartView: View {
    let points: [TokenUsageWidgetEntry.HistoryPoint]

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            let maxTokSec = points.map { $0.tokensPerSecond }.max() ?? 1
            let minTokSec = points.map { $0.tokensPerSecond }.min() ?? 0
            let range = max(maxTokSec - minTokSec, 1)

            Path { path in
                for (index, point) in points.enumerated() {
                    let x = width * CGFloat(index) / CGFloat(max(points.count - 1, 1))
                    let normalizedY = (point.tokensPerSecond - minTokSec) / range
                    let y = height * (1 - CGFloat(normalizedY))

                    if index == 0 {
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                }
            }
            .stroke(
                LinearGradient(
                    colors: [.cyan, .teal, .green],
                    startPoint: .leading,
                    endPoint: .trailing
                ),
                style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
            )

            // Area fill
            Path { path in
                path.move(to: CGPoint(x: 0, y: height))
                for (index, point) in points.enumerated() {
                    let x = width * CGFloat(index) / CGFloat(max(points.count - 1, 1))
                    let normalizedY = (point.tokensPerSecond - minTokSec) / range
                    let y = height * (1 - CGFloat(normalizedY))
                    path.addLine(to: CGPoint(x: x, y: y))
                }
                path.addLine(to: CGPoint(x: width, y: height))
                path.closeSubpath()
            }
            .fill(
                LinearGradient(
                    colors: [.cyan.opacity(0.3), .teal.opacity(0.1), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }
}

struct WidgetActionButton: View {
    let icon: String
    let label: String
    let color: Color

    var body: some View {
        Button(intent: OpenAppIntent()) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundColor(color)
                Text(label)
                    .font(.caption.weight(.medium))
                    .foregroundColor(.primary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color(UIColor.tertiarySystemBackground))
            .cornerRadius(6)
        }
        .buttonStyle(.plain)
    }
}

struct OpenAppIntent: AppIntent {
    static let title: LocalizedStringResource = "Open JARVIS"
    static let description = IntentDescription("Open the JARVIS app")

    func perform() async throws -> some IntentResult {
        return .result(dialog: "Opening JARVIS")
    }
}

private func formatDuration(_ seconds: TimeInterval) -> String {
    let mins = Int(seconds) / 60
    let secs = Int(seconds) % 60
    if mins > 0 {
        return "\(mins)m \(secs)s"
    }
    return "\(secs)s"
}
