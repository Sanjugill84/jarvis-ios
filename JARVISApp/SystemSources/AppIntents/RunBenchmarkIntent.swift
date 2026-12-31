//
//  RunBenchmarkIntent.swift
//  JARVISApp
//
//  Run model benchmark with configurable tokens intent.
//

import Foundation
import AppIntents

@available(iOS 16.0, *)
@preconcurrency
struct RunBenchmarkIntent: AppIntent {
    static let title: LocalizedStringResource = "Run JARVIS Benchmark"
    static let description = IntentDescription(
        "Run a performance benchmark on the current or specified model. Measures tokens per second and latency.",
        categoryName: "Performance",
        searchKeywords: ["benchmark", "performance", "speed", "tokens", "test"]
    )

    @Parameter(title: "Model", description: "Model to benchmark (uses current model if not specified)")
    var model: JARVISModelEntity?

    @Parameter(title: "Tokens", description: "Number of tokens to generate (64-512)", default: 64)
    var tokens: Int

    @Parameter(title: "Runs", description: "Number of benchmark runs to average", default: 3)
    var runs: Int

    @Parameter(title: "Save Result", description: "Save benchmark result for history", default: true)
    var saveResult: Bool

    public init() {}

    public init(model: JARVISModelEntity? = nil, tokens: Int = 64, runs: Int = 3, saveResult: Bool = true) {
        self.model = model
        self.tokens = max(16, min(512, tokens))
        self.runs = max(1, min(10, runs))
        self.saveResult = saveResult
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let appState = await MainActor.run { AppState.shared }
        let modelManager = await MainActor.run { ModelManager.shared }
        let inferenceManager = await MainActor.run { appState.inferenceManager }

        // Select model if specified
        if let modelEntity = model,
           let selectedModel = await MainActor.run ({ modelManager.availableModels.first(where: { $0.id == modelEntity.id }) }) {
            await MainActor.run { appState.selectModel(selectedModel) }
            // Wait for model to load if needed
            if selectedModel.isLocal && !inferenceManager.isModelLoaded {
                await inferenceManager.loadModel(selectedModel)
            }
        }

        guard await MainActor.run ({ inferenceManager.isModelLoaded }) else {
            throw IntentError("No model loaded. Please select and load a model first.")
        }

        // Run benchmark multiple times
        var results: [Double] = []
        var allStats: [GenerationStats] = []

        for run in 1...runs {
            if let tokSec = await inferenceManager.runBenchmark(tokens: tokens) {
                results.append(tokSec)
            }
            if let stats = await MainActor.run ({ inferenceManager.lastStats }) {
                allStats.append(stats)
            }
            // Small delay between runs
            if run < runs {
                try await Task.sleep(nanoseconds: 500_000_000) // 0.5s
            }
        }

        guard !results.isEmpty else {
            throw IntentError("Benchmark failed to produce results")
        }

        let avgTokSec = results.reduce(0, +) / Double(results.count)
        let minTokSec = results.min() ?? 0
        let maxTokSec = results.max() ?? 0
        let avgLatency = allStats.isEmpty ? 0 : allStats.map { $0.latencyMs }.reduce(0, +) / Double(allStats.count)
        let modelName = await MainActor.run ({ appState.currentModel?.name ?? "Unknown" })
        let modelId = await MainActor.run ({ appState.currentModel?.id ?? "unknown" })

        // Save result if requested
        var resultId = ""
        if saveResult {
            resultId = await saveBenchmarkResult(
                modelId: modelId,
                modelName: modelName,
                tokensPerSecond: avgTokSec,
                promptTokens: tokens,
                generatedTokens: tokens,
                latencyMs: avgLatency,
                memoryUsedMB: getMemoryUsageMB()
            )
        }

        let output = """
        Benchmark Complete: \(modelName)
        
        Runs: \(runs) × \(tokens) tokens
        Average: \(String(format: "%.1f", avgTokSec)) tok/s
        Range: \(String(format: "%.1f", minTokSec)) - \(String(format: "%.1f", maxTokSec)) tok/s
        Avg Latency: \(String(format: "%.0f", avgLatency)) ms
        \(resultId.isEmpty ? "" : "Saved as: \(resultId)")
        """

        return .result(
            value: output,
            dialog: "Benchmark complete. \(String(format: "%.1f", avgTokSec)) tokens per second.",
            view: BenchmarkResultView(
                modelName: modelName,
                runs: runs,
                tokens: tokens,
                avgTokSec: avgTokSec,
                minTokSec: minTokSec,
                maxTokSec: maxTokSec,
                avgLatency: avgLatency,
                allResults: results
            )
        )
    }

    private func saveBenchmarkResult(
        modelId: String,
        modelName: String,
        tokensPerSecond: Double,
        promptTokens: Int,
        generatedTokens: Int,
        latencyMs: Double,
        memoryUsedMB: Double
    ) async -> String {
        let result = JARVISBenchmarkEntity(
            id: UUID().uuidString,
            modelId: modelId,
            modelName: modelName,
            tokensPerSecond: tokensPerSecond,
            promptTokens: promptTokens,
            generatedTokens: generatedTokens,
            latencyMs: latencyMs,
            memoryUsedMB: memoryUsedMB,
            timestamp: Date()
        )

        // Save to UserDefaults for history
        let defaults = UserDefaults(suiteName: "group.com.sanju.jarvis.agi") ?? .standard
        var history = defaults.array(forKey: "jarvis.benchmarks") as? [[String: Any]] ?? []
        history.insert(result.toDictionary(), at: 0)
        if history.count > 50 { history = Array(history.prefix(50)) }
        defaults.set(history, forKey: "jarvis.benchmarks")

        return result.id
    }

    private func getMemoryUsageMB() -> Double {
        #if canImport(Darwin)
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result: kern_return_t = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), rebound, &count)
            }
        }
        if result == KERN_SUCCESS {
            return Double(info.phys_footprint) / 1_048_576
        }
        #endif
        return 0
    }
}

/// Result view for benchmark
@available(iOS 16.0, *)
struct BenchmarkResultView: View {
    let modelName: String
    let runs: Int
    let tokens: Int
    let avgTokSec: Double
    let minTokSec: Double
    let maxTokSec: Double
    let avgLatency: Double
    let allResults: [Double]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "speedometer")
                    .foregroundColor(.green)
                Text("Benchmark: \(modelName)")
                    .font(.headline)
                Spacer()
            }

            HStack(spacing: 20) {
                StatCard(title: "Average", value: String(format: "%.1f", avgTokSec), unit: "tok/s", color: .cyan)
                StatCard(title: "Best", value: String(format: "%.1f", maxTokSec), unit: "tok/s", color: .green)
                StatCard(title: "Latency", value: String(format: "%.0f", avgLatency), unit: "ms", color: .orange)
            }

            if runs > 1 {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Individual Runs")
                        .font(.caption.weight(.medium))
                        .foregroundColor(.secondary)
                    HStack(spacing: 8) {
                        ForEach(Array(allResults.enumerated()), id: \.offset) { index, result in
                            VStack(spacing: 4) {
                                Text("Run \(index + 1)")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                Text(String(format: "%.1f", result))
                                    .font(.title3.weight(.bold).monospaced())
                                    .foregroundColor(.primary)
                                Text("tok/s")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color(UIColor.tertiarySystemBackground))
                            .cornerRadius(8)
                        }
                    }
                }
            }
        }
        .padding()
    }
}

@available(iOS 16.0, *)
struct StatCard: View {
    let title: String
    let value: String
    let unit: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            Text(value)
                .font(.title2.weight(.bold).monospaced())
                .foregroundColor(color)
            Text(unit)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(color.opacity(0.1))
        .cornerRadius(12)
    }
}

extension JARVISBenchmarkEntity {
    func toDictionary() -> [String: Any] {
        [
            "id": id,
            "modelId": modelId,
            "modelName": modelName,
            "tokensPerSecond": tokensPerSecond,
            "promptTokens": promptTokens,
            "generatedTokens": generatedTokens,
            "latencyMs": latencyMs,
            "memoryUsedMB": memoryUsedMB,
            "timestamp": timestamp.timeIntervalSince1970
        ]
    }
}
