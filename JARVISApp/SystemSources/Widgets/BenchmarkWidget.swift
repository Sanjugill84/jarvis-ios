//
//  BenchmarkWidget.swift
//  JARVISApp
//
//  Widget showing recent benchmark results and model comparison.
//

import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Widget Configuration

struct BenchmarkWidget: Widget {
    let kind: String = "BenchmarkWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: BenchmarkWidgetIntent.self, provider: BenchmarkWidgetProvider()) { entry in
            BenchmarkWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("JARVIS Benchmarks")
        .description("Recent PP/TG, model comparison")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

// MARK: - Widget Intent

struct BenchmarkWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Benchmark Widget"
    static var description: IntentDescription = "Configure benchmark widget display"

    @Parameter(title: "Show Comparison", default: true)
    var showComparison: Bool

    @Parameter(title: "Max Results", default: 5)
    var maxResults: Int

    @Parameter(title: "Update Interval", default: 600)
    var updateInterval: Int
}

// MARK: - Widget Provider

struct BenchmarkWidgetProvider: AppIntentTimelineProvider {
    typealias Entry = BenchmarkWidgetEntry
    typealias Intent = BenchmarkWidgetIntent

    func placeholder(in context: Context) -> BenchmarkWidgetEntry {
        BenchmarkWidgetEntry.placeholder()
    }

    func snapshot(for configuration: BenchmarkWidgetIntent, in context: Context) async -> BenchmarkWidgetEntry {
        await BenchmarkWidgetEntry.current(configuration: configuration)
    }

    func timeline(for configuration: BenchmarkWidgetIntent, in context: Context) async -> Timeline<BenchmarkWidgetEntry> {
        let entries = await generateTimeline(configuration: configuration)
        return Timeline(entries: entries, policy: .after(Date().addingTimeInterval(TimeInterval(configuration.updateInterval))))
    }

    private func generateTimeline(configuration: BenchmarkWidgetIntent) async -> [BenchmarkWidgetEntry] {
        var entries: [BenchmarkWidgetEntry] = []
        let now = Date()

        for i in 0..<4 {
            let date = now.addingTimeInterval(TimeInterval(i * configuration.updateInterval))
            let entry = await BenchmarkWidgetEntry.current(configuration: configuration, date: date)
            entries.append(entry)
        }

        return entries
    }
}

// MARK: - Widget Entry

struct BenchmarkWidgetEntry: TimelineEntry {
    let date: Date
    let configuration: BenchmarkWidgetIntent
    let results: [BenchmarkResult]
    let bestModel: String?
    let bestSpeed: Double
    let comparison: [ModelComparison]?

    struct BenchmarkResult: Identifiable {
        let id: String
        let modelName: String
        let modelId: String
        let tokensPerSecond: Double
        let latencyMs: Double
        let tokens: Int
        let timestamp: Date
        let isCurrentModel: Bool
    }

    struct ModelComparison: Identifiable {
        let id = UUID()
        let modelName: String
        let avgSpeed: Double
        let bestSpeed: Double
        let avgLatency: Double
        let runCount: Int
        let isBest: Bool
    }

    static func placeholder() -> BenchmarkWidgetEntry {
        let now = Date()
        return BenchmarkWidgetEntry(
            date: now,
            configuration: BenchmarkWidgetIntent(),
            results: [
                BenchmarkResult(id: "1", modelName: "Qwen 3.5 1.5B", modelId: "qwen3.5-1.5b", tokensPerSecond: 38.5, latencyMs: 42, tokens: 64, timestamp: now.addingTimeInterval(-300), isCurrentModel: true),
                BenchmarkResult(id: "2", modelName: "Llama 3.2 1B", modelId: "llama3.2-1b", tokensPerSecond: 42.1, latencyMs: 38, tokens: 64, timestamp: now.addingTimeInterval(-600), isCurrentModel: false),
                BenchmarkResult(id: "3", modelName: "Phi 3.5 Mini", modelId: "phi3.5-mini", tokensPerSecond: 35.8, latencyMs: 45, tokens: 64, timestamp: now.addingTimeInterval(-900), isCurrentModel: false),
            ],
            bestModel: "Llama 3.2 1B",
            bestSpeed: 42.1,
            comparison: [
                ModelComparison(modelName: "Qwen 3.5 1.5B", avgSpeed: 38.2, bestSpeed: 39.1, avgLatency: 43, runCount: 5, isBest: false),
                ModelComparison(modelName: "Llama 3.2 1B", avgSpeed: 41.5, bestSpeed: 42.1, avgLatency: 39, runCount: 3, isBest: true),
                ModelComparison(modelName: "Phi 3.5 Mini", avgSpeed: 35.2, bestSpeed: 36.0, avgLatency: 46, runCount: 2, isBest: false),
            ]
        )
    }

    static func current(configuration: BenchmarkWidgetIntent, date: Date = Date()) async -> BenchmarkWidgetEntry {
        let defaults = UserDefaults(suiteName: "group.com.sanju.jarvis.agi") ?? .standard
        let history = defaults.array(forKey: "jarvis.benchmarks") as? [[String: Any]] ?? []

        let results = history.compactMap { dict -> BenchmarkResult? in
            guard
                let id = dict["id"] as? String,
                let modelId = dict["modelId"] as? String,
                let modelName = dict["modelName"] as? String,
                let tokSec = dict["tokensPerSecond"] as? Double,
                let latencyMs = dict["latencyMs"] as? Double,
                let tokens = dict["generatedTokens"] as? Int,
                let timestamp = dict["timestamp"] as? TimeInterval
            else { return nil }

            return BenchmarkResult(
                id: id,
                modelName: modelName,
                modelId: modelId,
                tokensPerSecond: tokSec,
                latencyMs: latencyMs,
                tokens: tokens,
                timestamp: Date(timeIntervalSince1970: timestamp),
                isCurrentModel: false // Would check against current model
            )
        }.sorted { $0.timestamp > $1.timestamp }

        let limitedResults = Array(results.prefix(configuration.maxResults))

        // Calculate best
        let best = results.max(by: { $0.tokensPerSecond < $1.tokensPerSecond })
        let bestModel = best?.modelName
        let bestSpeed = best?.tokensPerSecond ?? 0

        // Generate comparison
        var comparison: [ModelComparison]? = nil
        if configuration.showComparison {
            let grouped = Dictionary(grouping: results, by: { $0.modelName })
            comparison = grouped.map { (name, modelResults) in
                let avgSpeed = modelResults.map { $0.tokensPerSecond }.reduce(0, +) / Double(modelResults.count)
                let bestSpeed = modelResults.map { $0.tokensPerSecond }.max() ?? 0
                let avgLatency = modelResults.map { $0.latencyMs }.reduce(0, +) / Double(modelResults.count)
                return ModelComparison(
                    modelName: name,
                    avgSpeed: avgSpeed,
                    bestSpeed: bestSpeed,
                    avgLatency: avgLatency,
                    runCount: modelResults.count,
                    isBest: name == bestModel
                )
            }.sorted { $0.avgSpeed > $1.avgSpeed }
        }

        return BenchmarkWidgetEntry(
            date: date,
            configuration: configuration,
            results: limitedResults,
            bestModel: bestModel,
            bestSpeed: bestSpeed,
            comparison: comparison
        )
    }
}

// MARK: - Widget Views

struct BenchmarkWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    var entry: BenchmarkWidgetEntry

    var body: some View {
        switch family {
        case .systemMedium:
            MediumBenchmarkView(entry: entry)
        case .systemLarge:
            LargeBenchmarkView(entry: entry)
        default:
            MediumBenchmarkView(entry: entry)
        }
    }
}

struct MediumBenchmarkView: View {
    var entry: BenchmarkWidgetEntry

    var body: some View {
        HStack(spacing: 16) {
            // Left: Recent results
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "speedometer")
                        .foregroundColor(.green)
                    Text("Recent Benchmarks")
                        .font(.headline.weight(.semibold))
                    Spacer()
                }

                if entry.results.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "speedometer")
                            .font(.system(size: 30))
                            .foregroundColor(.secondary)
                        Text("No benchmarks yet")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("Run a benchmark in the app")
                            .font(.caption2)
                            .foregroundColor(.tertiary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ForEach(entry.results) { result in
                        BenchmarkRowView(result: result)
                    }
                }
            }

            Spacer()

            // Right: Best & comparison
            VStack(alignment: .trailing, spacing: 12) {
                // Best model
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Best Performance")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    if let bestModel = entry.bestModel {
                        Text(bestModel)
                            .font(.subheadline.weight(.semibold))
                        Text("\(String(format: "%.1f", entry.bestSpeed)) tok/s")
                            .font(.title2.weight(.bold).monospaced())
                            .foregroundColor(.green)
                    }
                }
                .frame(width: 120)
                .padding()
                .background(Color.green.opacity(0.1))
                .cornerRadius(12)

                Divider()

                // Comparison
                if let comparison = entry.comparison, entry.configuration.showComparison {
                    VStack(alignment: .trailing, spacing: 8) {
                        Text("Model Comparison")
                            .font(.caption.weight(.medium))
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .trailing)

                        ForEach(comparison.prefix(3)) { comp in
                            ComparisonRow(comp: comp)
                        }
                    }
                }

                // Quick action
                Button(intent: RunBenchmarkShortcut()) {
                    HStack {
                        Image(systemName: "speedometer")
                        Text("Run Benchmark")
                    }
                    .font(.caption.weight(.medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.green)
                    .cornerRadius(8)
                }
                .buttonStyle(.plain)
            }
            .frame(width: 130)
        }
        .padding()
    }
}

struct LargeBenchmarkView: View {
    var entry: BenchmarkWidgetEntry

    var body: some View {
        VStack(spacing: 16) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Benchmarks")
                        .font(.title.weight(.bold))
                    Text("Model Performance Comparison")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                Spacer()
                if let bestModel = entry.bestModel {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Best: \(bestModel)")
                            .font(.caption.weight(.medium))
                        Text("\(String(format: "%.1f", entry.bestSpeed)) tok/s")
                            .font(.title3.weight(.bold).monospaced())
                            .foregroundColor(.green)
                    }
                }
            }

            // Recent results table
            VStack(alignment: .leading, spacing: 8) {
                Text("Recent Runs")
                    .font(.caption.weight(.medium))
                    .foregroundColor(.secondary)

                if entry.results.isEmpty {
                    Text("No benchmark results yet. Run a benchmark to see data here.")
                        .font(.body)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 100)
                } else {
                    VStack(spacing: 0) {
                        // Header
                        HStack {
                            Text("Model").font(.caption2).foregroundColor(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                            Text("Speed").font(.caption2).foregroundColor(.secondary).frame(width: 70, alignment: .trailing)
                            Text("Latency").font(.caption2).foregroundColor(.secondary).frame(width: 60, alignment: .trailing)
                            Text("Tokens").font(.caption2).foregroundColor(.secondary).frame(width: 50, alignment: .trailing)
                            Text("Time").font(.caption2).foregroundColor(.secondary).frame(width: 70, alignment: .trailing)
                        }
                        .padding(.vertical, 6)
                        .background(Color(UIColor.tertiarySystemBackground))

                        ForEach(entry.results) { result in
                            HStack {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(result.isCurrentModel ? .cyan : .gray)
                                        .frame(width: 6, height: 6)
                                    Text(result.modelName)
                                        .font(.caption)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                Text(String(format: "%.1f", result.tokensPerSecond))
                                    .font(.caption.monospaced())
                                    .foregroundColor(.teal)
                                    .frame(width: 70, alignment: .trailing)

                                Text("\(Int(result.latencyMs))ms")
                                    .font(.caption.monospaced())
                                    .foregroundColor(.orange)
                                    .frame(width: 60, alignment: .trailing)

                                Text("\(result.tokens)")
                                    .font(.caption.monospaced())
                                    .foregroundColor(.cyan)
                                    .frame(width: 50, alignment: .trailing)

                                Text(RelativeDateTimeFormatter().localizedString(for: result.timestamp, relativeTo: Date()))
                                    .font(.caption2)
                                    .foregroundColor(.tertiary)
                                    .frame(width: 70, alignment: .trailing)
                            }
                            .padding(.vertical, 8)
                            if result.id != entry.results.last?.id {
                                Divider()
                            }
                        }
                    }
                    .background(Color(UIColor.tertiarySystemBackground))
                    .cornerRadius(10)
                }
            }

            // Comparison chart
            if let comparison = entry.comparison, entry.configuration.showComparison {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Average Performance by Model")
                        .font(.caption.weight(.medium))
                        .foregroundColor(.secondary)

                    ComparisonBarChart(models: comparison)
                        .frame(height: 120)
                }
            }

            // Quick actions
            HStack(spacing: 12) {
                Button(intent: RunBenchmarkShortcut()) {
                    Label("Run Benchmark", systemImage: "speedometer")
                        .font(.caption.weight(.medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.green)
                        .cornerRadius(10)
                }
                .buttonStyle(.plain)

                Button(intent: OpenAppIntent()) {
                    Label("View Details", systemImage: "chart.bar.doc.horizontal")
                        .font(.caption.weight(.medium))
                        .foregroundColor(.blue)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.blue.opacity(0.1))
                        .cornerRadius(10)
                }
                .buttonStyle(.plain)

                Spacer()
            }
        }
        .padding()
    }
}

// MARK: - Helper Views

struct BenchmarkRowView: View {
    let result: BenchmarkWidgetEntry.BenchmarkResult

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(result.isCurrentModel ? .cyan : .gray)
                        .frame(width: 6, height: 6)
                    Text(result.modelName)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                }
                Spacer()
                Text(RelativeDateTimeFormatter().localizedString(for: result.timestamp, relativeTo: Date()))
                    .font(.caption2)
                    .foregroundColor(.tertiary)
            }

            HStack(spacing: 12) {
                MetricBadge(value: String(format: "%.1f", result.tokensPerSecond), label: "tok/s", color: .teal)
                MetricBadge(value: "\(Int(result.latencyMs))", label: "ms", color: .orange)
                MetricBadge(value: "\(result.tokens)", label: "tokens", color: .cyan)
            }
        }
        .padding(.vertical, 4)
    }
}

struct ComparisonRow: View {
    let comp: BenchmarkWidgetEntry.ModelComparison

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack {
                if comp.isBest {
                    Image(systemName: "crown.fill")
                        .foregroundColor(.yellow)
                        .font(.caption2)
                }
                Text(comp.modelName)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }

            HStack(spacing: 8) {
                Text(String(format: "%.1f", comp.avgSpeed))
                    .font(.caption.monospaced())
                    .foregroundColor(.teal)
                Text("tok/s")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

struct ComparisonBarChart: View {
    let models: [BenchmarkWidgetEntry.ModelComparison]

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            let maxSpeed = models.map { $0.avgSpeed }.max() ?? 1
            let barWidth = width / CGFloat(models.count * 2)

            HStack(alignment: .bottom, spacing: barWidth) {
                ForEach(models) { model in
                    VStack(spacing: 4) {
                        // Bar
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.gray.opacity(0.2))
                                .frame(width: barWidth, height: height - 40)

                            RoundedRectangle(cornerRadius: 4)
                                .fill(
                                    model.isBest ?
                                    LinearGradient(colors: [.yellow, .orange], startPoint: .bottom, endPoint: .top) :
                                    LinearGradient(colors: [.cyan, .teal], startPoint: .bottom, endPoint: .top)
                                )
                                .frame(width: barWidth, height: max(2, (height - 40) * CGFloat(model.avgSpeed / maxSpeed)))
                        }

                        // Labels
                        VStack(spacing: 2) {
                            Text(String(format: "%.1f", model.avgSpeed))
                                .font(.caption2.weight(.bold).monospaced())
                                .foregroundColor(model.isBest ? .orange : .teal)
                            Text(model.modelName)
                                .font(.system(size: 8))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                                .frame(width: barWidth * 2)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
    }
}

struct MetricBadge: View {
    let value: String
    let label: String
    let color: Color

    var body: some View {
        HStack(spacing: 2) {
            Text(value)
                .font(.caption.weight(.bold).monospaced())
                .foregroundColor(color)
            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(color.opacity(0.1))
        .cornerRadius(4)
    }
}

struct OpenAppIntent: AppIntent {
    static let title: LocalizedStringResource = "Open JARVIS"
    static let description = IntentDescription("Open the JARVIS app")

    func perform() async throws -> some IntentResult {
        return .result(dialog: "Opening JARVIS")
    }
}

/// Shortcut intent for running benchmark from widget
@available(iOS 16.0, *)
struct RunBenchmarkShortcut: AppIntent {
    static let title: LocalizedStringResource = "Run Benchmark"
    static let description = IntentDescription("Run a quick benchmark")

    func perform() async throws -> some IntentResult {
        return .result(dialog: "Starting benchmark...")
    }
}
