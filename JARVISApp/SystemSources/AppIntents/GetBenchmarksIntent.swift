//
//  GetBenchmarksIntent.swift
//  JARVISApp
//
//  Get recent benchmark results intent.
//

import Foundation
import AppIntents

@available(iOS 16.0, *)
@preconcurrency
struct GetBenchmarksIntent: AppIntent {
    static let title: LocalizedStringResource = "Get JARVIS Benchmarks"
    static let description = IntentDescription(
        "Retrieve recent benchmark results for model performance comparison.",
        categoryName: "Performance",
        searchKeywords: ["benchmark", "results", "history", "performance", "compare"]
    )

    @Parameter(title: "Model", description: "Filter by specific model (shows all if not specified)")
    var model: JARVISModelEntity?

    @Parameter(title: "Limit", description: "Maximum number of results to return", default: 10)
    var limit: Int

    @Parameter(title: "Sort By", description: "Sort order for results", default: .date)
    var sortBy: BenchmarkSortOrder

    public init() {}

    public init(model: JARVISModelEntity? = nil, limit: Int = 10, sortBy: BenchmarkSortOrder = .date) {
        self.model = model
        self.limit = max(1, min(50, limit))
        self.sortBy = sortBy
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let defaults = UserDefaults(suiteName: "group.com.sanju.jarvis.agi") ?? .standard
        let history = defaults.array(forKey: "jarvis.benchmarks") as? [[String: Any]] ?? []

        var results = history.compactMap { dict -> JARVISBenchmarkEntity? in
            guard
                let id = dict["id"] as? String,
                let modelId = dict["modelId"] as? String,
                let modelName = dict["modelName"] as? String,
                let tokSec = dict["tokensPerSecond"] as? Double,
                let promptTokens = dict["promptTokens"] as? Int,
                let generatedTokens = dict["generatedTokens"] as? Int,
                let latencyMs = dict["latencyMs"] as? Double,
                let memoryMB = dict["memoryUsedMB"] as? Double,
                let timestamp = dict["timestamp"] as? TimeInterval
            else { return nil }

            return JARVISBenchmarkEntity(
                id: id,
                modelId: modelId,
                modelName: modelName,
                tokensPerSecond: tokSec,
                promptTokens: promptTokens,
                generatedTokens: generatedTokens,
                latencyMs: latencyMs,
                memoryUsedMB: memoryMB,
                timestamp: Date(timeIntervalSince1970: timestamp)
            )
        }

        // Filter by model if specified
        if let modelEntity = model {
            results = results.filter { $0.modelId == modelEntity.id }
        }

        // Sort
        switch sortBy {
        case .date:
            results.sort { $0.timestamp > $1.timestamp }
        case .speed:
            results.sort { $0.tokensPerSecond > $1.tokensPerSecond }
        case .latency:
            results.sort { $0.latencyMs < $1.latencyMs }
        case .model:
            results.sort { $0.modelName < $1.modelName }
        }

        // Limit
        let limited = Array(results.prefix(limit))

        if limited.isEmpty {
            return .result(
                value: "No benchmark results found\(model != nil ? " for \(model!.name)" : "").",
                dialog: "No benchmarks found.",
                view: EmptyBenchmarksView()
            )
        }

        var output = "Recent Benchmarks (\(limited.count) results):\n\n"
        for (index, result) in limited.enumerated() {
            output += """
            \(index + 1). \(result.modelName)
               \(String(format: "%.1f", result.tokensPerSecond)) tok/s · \(Int(result.latencyMs))ms · \(result.generatedTokens) tokens
               \(RelativeDateTimeFormatter().localizedString(for: result.timestamp, relativeTo: Date()))
            
            """
        }

        // Best result
        if let best = results.max(by: { $0.tokensPerSecond < $1.tokensPerSecond }) {
            output += "\nBest Overall: \(best.modelName) at \(String(format: "%.1f", best.tokensPerSecond)) tok/s"
        }

        return .result(
            value: output,
            dialog: "Found \(limited.count) benchmark results.",
            view: BenchmarksListView(results: limited, sortBy: sortBy)
        )
    }
}

@available(iOS 16.0, *)
enum BenchmarkSortOrder: String, AppEnum, CaseIterable, Sendable {
    case date = "date"
    case speed = "speed"
    case latency = "latency"
    case model = "model"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Sort Order"
    static var caseDisplayRepresentations: [BenchmarkSortOrder: DisplayRepresentation] = [
        .date: "Most Recent",
        .speed: "Fastest First",
        .latency: "Lowest Latency",
        .model: "By Model Name"
    ]
}

/// View for benchmarks list
@available(iOS 16.0, *)
struct BenchmarksListView: View {
    let results: [JARVISBenchmarkEntity]
    let sortBy: BenchmarkSortOrder

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "speedometer")
                    .foregroundColor(.green)
                Text("Benchmark Results")
                    .font(.headline)
                Spacer()
                Text("Sorted by \(sortBy.displayName)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            ForEach(results) { result in
                BenchmarkRowView(result: result)
            }

            // Summary
            if results.count > 1 {
                Divider()
                let bestSpeed = results.max(by: { $0.tokensPerSecond < $1.tokensPerSecond })!
                let bestLatency = results.min(by: { $0.latencyMs < $1.latencyMs })!
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Fastest")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Text("\(bestSpeed.modelName): \(String(format: "%.1f", bestSpeed.tokensPerSecond)) tok/s")
                            .font(.caption.weight(.medium))
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Lowest Latency")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Text("\(bestLatency.modelName): \(Int(bestLatency.latencyMs))ms")
                            .font(.caption.weight(.medium))
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding()
    }
}

extension BenchmarkSortOrder {
    var displayName: String {
        switch self {
        case .date: return "Date"
        case .speed: return "Speed"
        case .latency: return "Latency"
        case .model: return "Model"
        }
    }
}

@available(iOS 16.0, *)
struct BenchmarkRowView: View {
    let result: JARVISBenchmarkEntity

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(result.modelName)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(RelativeDateTimeFormatter().localizedString(for: result.timestamp, relativeTo: Date()))
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            HStack(spacing: 16) {
                MetricBadge(value: String(format: "%.1f", result.tokensPerSecond), label: "tok/s", color: .teal)
                MetricBadge(value: "\(Int(result.latencyMs))", label: "ms", color: .orange)
                MetricBadge(value: "\(result.generatedTokens)", label: "tokens", color: .cyan)
                if result.memoryUsedMB > 0 {
                    MetricBadge(value: String(format: "%.0f", result.memoryUsedMB), label: "MB", color: .purple)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

@available(iOS 16.0, *)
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

@available(iOS 16.0, *)
struct EmptyBenchmarksView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "speedometer")
                .font(.system(size: 40))
                .foregroundColor(.secondary)
            Text("No Benchmarks Yet")
                .font(.headline)
            Text("Run a benchmark to see results here.")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}

/// Intent to compare two models
@available(iOS 16.0, *)
@preconcurrency
struct CompareModelsIntent: AppIntent {
    static let title: LocalizedStringResource = "Compare JARVIS Models"
    static let description = IntentDescription("Compare benchmark results between two models")

    @Parameter(title: "Model A")
    var modelA: JARVISModelEntity

    @Parameter(title: "Model B")
    var modelB: JARVISModelEntity

    public init() {}

    public init(modelA: JARVISModelEntity, modelB: JARVISModelEntity) {
        self.modelA = modelA
        self.modelB = modelB
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let defaults = UserDefaults(suiteName: "group.com.sanju.jarvis.agi") ?? .standard
        let history = defaults.array(forKey: "jarvis.benchmarks") as? [[String: Any]] ?? []

        let resultsA = history.compactMap { dict -> JARVISBenchmarkEntity? in
            guard
                let id = dict["id"] as? String,
                let modelId = dict["modelId"] as? String,
                modelId == modelA.id,
                let modelName = dict["modelName"] as? String,
                let tokSec = dict["tokensPerSecond"] as? Double,
                let promptTokens = dict["promptTokens"] as? Int,
                let generatedTokens = dict["generatedTokens"] as? Int,
                let latencyMs = dict["latencyMs"] as? Double,
                let memoryMB = dict["memoryUsedMB"] as? Double,
                let timestamp = dict["timestamp"] as? TimeInterval
            else { return nil }

            return JARVISBenchmarkEntity(
                id: id, modelId: modelId, modelName: modelName,
                tokensPerSecond: tokSec, promptTokens: promptTokens,
                generatedTokens: generatedTokens, latencyMs: latencyMs,
                memoryUsedMB: memoryMB, timestamp: Date(timeIntervalSince1970: timestamp)
            )
        }

        let resultsB = history.compactMap { dict -> JARVISBenchmarkEntity? in
            guard
                let id = dict["id"] as? String,
                let modelId = dict["modelId"] as? String,
                modelId == modelB.id,
                let modelName = dict["modelName"] as? String,
                let tokSec = dict["tokensPerSecond"] as? Double,
                let promptTokens = dict["promptTokens"] as? Int,
                let generatedTokens = dict["generatedTokens"] as? Int,
                let latencyMs = dict["latencyMs"] as? Double,
                let memoryMB = dict["memoryUsedMB"] as? Double,
                let timestamp = dict["timestamp"] as? TimeInterval
            else { return nil }

            return JARVISBenchmarkEntity(
                id: id, modelId: modelId, modelName: modelName,
                tokensPerSecond: tokSec, promptTokens: promptTokens,
                generatedTokens: generatedTokens, latencyMs: latencyMs,
                memoryUsedMB: memoryMB, timestamp: Date(timeIntervalSince1970: timestamp)
            )
        }

        guard !resultsA.isEmpty || !resultsB.isEmpty else {
            throw IntentError("No benchmark data for either model")
        }

        let avgA = resultsA.isEmpty ? 0 : resultsA.map { $0.tokensPerSecond }.reduce(0, +) / Double(resultsA.count)
        let avgB = resultsB.isEmpty ? 0 : resultsB.map { $0.tokensPerSecond }.reduce(0, +) / Double(resultsB.count)
        let latencyA = resultsA.isEmpty ? 0 : resultsA.map { $0.latencyMs }.reduce(0, +) / Double(resultsA.count)
        let latencyB = resultsB.isEmpty ? 0 : resultsB.map { $0.latencyMs }.reduce(0, +) / Double(resultsB.count)

        let faster = avgA > avgB ? modelA.name : modelB.name
        let speedDiff = abs(avgA - avgB)
        let pctDiff = max(avgA, avgB) > 0 ? (speedDiff / max(avgA, avgB)) * 100 : 0

        var output = """
        Model Comparison: \(modelA.name) vs \(modelB.name)
        
        \(modelA.name):
        • Runs: \(resultsA.count)
        • Avg Speed: \(String(format: "%.1f", avgA)) tok/s
        • Avg Latency: \(String(format: "%.0f", latencyA)) ms
        
        \(modelB.name):
        • Runs: \(resultsB.count)
        • Avg Speed: \(String(format: "%.1f", avgB)) tok/s
        • Avg Latency: \(String(format: "%.0f", latencyB)) ms
        
        Winner: \(faster) is \(String(format: "%.1f", pctDiff))% faster (\(String(format: "%.1f", speedDiff)) tok/s difference)
        """

        return .result(
            value: output,
            dialog: "\(faster) is faster by \(String(format: "%.1f", pctDiff))%.",
            view: CompareModelsView(
                modelA: modelA.name, modelB: modelB.name,
                avgA: avgA, avgB: avgB,
                latencyA: latencyA, latencyB: latencyB,
                countA: resultsA.count, countB: resultsB.count
            )
        )
    }
}

@available(iOS 16.0, *)
struct CompareModelsView: View {
    let modelA: String
    let modelB: String
    let avgA: Double
    let avgB: Double
    let latencyA: Double
    let latencyB: Double
    let countA: Int
    let countB: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Model Comparison")
                .font(.headline)

            HStack(spacing: 16) {
                ComparisonColumn(
                    name: modelA,
                    speed: avgA,
                    latency: latencyA,
                    runs: countA,
                    isWinner: avgA > avgB
                )
                ComparisonColumn(
                    name: modelB,
                    speed: avgB,
                    latency: latencyB,
                    runs: countB,
                    isWinner: avgB > avgA
                )
            }

            if avgA > 0 && avgB > 0 {
                let diff = abs(avgA - avgB)
                let pct = (diff / max(avgA, avgB)) * 100
                Text("\(avgA > avgB ? modelA : modelB) is \(String(format: "%.1f", pct))% faster")
                    .font(.caption.weight(.medium))
                    .foregroundColor(.green)
                    .padding(.top, 8)
            }
        }
        .padding()
    }
}

@available(iOS 16.0, *)
struct ComparisonColumn: View {
    let name: String
    let speed: Double
    let latency: Double
    let runs: Int
    let isWinner: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                if isWinner {
                    Image(systemName: "crown.fill")
                        .foregroundColor(.yellow)
                        .font(.caption)
                }
            }

            VStack(spacing: 6) {
                HStack {
                    Text("\(String(format: "%.1f", speed))")
                        .font(.title2.weight(.bold).monospaced())
                        .foregroundColor(.teal)
                    Text("tok/s")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                HStack {
                    Text("\(String(format: "%.0f", latency))")
                        .font(.title3.weight(.bold).monospaced())
                        .foregroundColor(.orange)
                    Text("ms latency")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Text("\(runs) runs")
                    .font(.caption2)
                    .foregroundColor(.tertiary)
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(Color(UIColor.tertiarySystemBackground))
            .cornerRadius(12)
        }
        .frame(maxWidth: .infinity)
    }
}
