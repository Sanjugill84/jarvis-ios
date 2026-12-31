//
//  RunBenchmarkShortcut.swift
//  JARVISApp
//
//  Shortcuts for quick performance testing.
//

import Foundation
import AppIntents

// MARK: - Run Benchmark Shortcut

@available(iOS 16.0, *)
struct RunBenchmarkShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Run Benchmark"
    static var description: LocalizedStringResource = "Run a performance benchmark on the current model"

    static var phrases: [LocalizedStringResource] = [
        "Run benchmark \(.applicationName)",
        "Benchmark \(.applicationName)",
        "Test speed \(.applicationName)",
        "JARVIS benchmark"
    ]

    static var intent: some AppIntent {
        RunBenchmarkIntent()
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Benchmark \(\.$tokens) tokens \(\.$runs) times")
    }
}

/// Shortcut for quick benchmark (single run, 64 tokens)
@available(iOS 16.0, *)
struct QuickBenchmarkShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Quick Benchmark"
    static var description: LocalizedStringResource = "Run a quick single-run benchmark"

    static var phrases: [LocalizedStringResource] = [
        "Quick benchmark \(.applicationName)",
        "Fast benchmark \(.applicationName)",
        "Quick test \(.applicationName)"
    ]

    static var intent: some AppIntent {
        RunBenchmarkIntent(tokens: 64, runs: 1, saveResult: true)
    }
}

/// Shortcut for thorough benchmark (3 runs, 128 tokens)
@available(iOS 16.0, *)
struct ThoroughBenchmarkShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Thorough Benchmark"
    static var description: LocalizedStringResource = "Run a thorough 3-run benchmark with 128 tokens"

    static var phrases: [LocalizedStringResource] = [
        "Thorough benchmark \(.applicationName)",
        "Full benchmark \(.applicationName)",
        "Complete test \(.applicationName)"
    ]

    static var intent: some AppIntent {
        RunBenchmarkIntent(tokens: 128, runs: 3, saveResult: true)
    }
}

/// Shortcut to benchmark specific model
@available(iOS 16.0, *)
struct BenchmarkModelShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Benchmark Model"
    static var description: LocalizedStringResource = "Run benchmark on a specific model"

    static var phrases: [LocalizedStringResource] = [
        "Benchmark model \(.applicationName)",
        "Test model speed \(.applicationName)",
        "Model performance \(.applicationName)"
    ]

    static var intent: some AppIntent {
        BenchmarkSpecificModelIntent()
    }
}

@available(iOS 16.0, *)
struct BenchmarkSpecificModelIntent: AppIntent {
    static let title: LocalizedStringResource = "Benchmark Specific Model"
    static let description = IntentDescription("Run benchmark on a specific model")

    @Parameter(title: "Model")
    var model: JARVISModelEntity

    @Parameter(title: "Tokens", description: "Tokens per run", default: 64)
    var tokens: Int

    @Parameter(title: "Runs", description: "Number of runs", default: 3)
    var runs: Int

    init() {}

    init(model: JARVISModelEntity, tokens: Int = 64, runs: Int = 3) {
        self.model = model
        self.tokens = max(16, min(512, tokens))
        self.runs = max(1, min(10, runs))
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let appState = await MainActor.run { AppState.shared }
        let modelManager = await MainActor.run { ModelManager.shared }
        let inferenceManager = await MainActor.run { appState.inferenceManager }

        // Select the model
        guard let targetModel = await MainActor.run ({ modelManager.availableModels.first(where: { $0.id == model.id }) }) else {
            throw IntentError("Model not found")
        }

        await MainActor.run { appState.selectModel(targetModel) }
        if targetModel.isLocal && !inferenceManager.isModelLoaded {
            await inferenceManager.loadModel(targetModel)
        }

        guard await MainActor.run ({ inferenceManager.isModelLoaded }) else {
            throw IntentError("Model failed to load")
        }

        var results: [Double] = []
        var allStats: [GenerationStats] = []

        for run in 1...runs {
            if let tokSec = await inferenceManager.runBenchmark(tokens: tokens) {
                results.append(tokSec)
            }
            if let stats = await MainActor.run ({ inferenceManager.lastStats }) {
                allStats.append(stats)
            }
            if run < runs {
                try await Task.sleep(nanoseconds: 500_000_000)
            }
        }

        guard !results.isEmpty else {
            throw IntentError("Benchmark failed")
        }

        let avgTokSec = results.reduce(0, +) / Double(results.count)
        let minTokSec = results.min() ?? 0
        let maxTokSec = results.max() ?? 0
        let avgLatency = allStats.isEmpty ? 0 : allStats.map { $0.latencyMs }.reduce(0, +) / Double(allStats.count)
        let modelName = targetModel.name

        // Save result
        let resultId = await saveBenchmarkResult(
            modelId: targetModel.id,
            modelName: modelName,
            tokensPerSecond: avgTokSec,
            promptTokens: tokens,
            generatedTokens: tokens,
            latencyMs: avgLatency,
            memoryUsedMB: getMemoryUsageMB()
        )

        let output = """
        Benchmark Complete: \(modelName)
        
        Runs: \(runs) × \(tokens) tokens
        Average: \(String(format: "%.1f", avgTokSec)) tok/s
        Range: \(String(format: "%.1f", minTokSec)) - \(String(format: "%.1f", maxTokSec)) tok/s
        Avg Latency: \(String(format: "%.0f", avgLatency)) ms
        Saved as: \(resultId)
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

/// Shortcut to compare current model with best
@available(iOS 16.0, *)
struct CompareWithBestShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Compare with Best"
    static var description: LocalizedStringResource = "Compare current model performance with best recorded"

    static var phrases: [LocalizedStringResource] = [
        "Compare with best \(.applicationName)",
        "Model comparison \(.applicationName)",
        "Best model \(.applicationName)"
    ]

    static var intent: some AppIntent {
        CompareWithBestIntent()
    }
}

@available(iOS 16.0, *)
struct CompareWithBestIntent: AppIntent {
    static let title: LocalizedStringResource = "Compare with Best"
    static let description = IntentDescription("Compare current model with best benchmark result")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let appState = await MainActor.run { AppState.shared }
        let defaults = UserDefaults(suiteName: "group.com.sanju.jarvis.agi") ?? .standard
        let history = defaults.array(forKey: "jarvis.benchmarks") as? [[String: Any]] ?? []

        let currentModel = await MainActor.run { appState.currentModel }
        guard let current = currentModel else {
            throw IntentError("No current model selected")
        }

        // Find best overall
        let allResults = history.compactMap { dict -> JARVISBenchmarkEntity? in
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
                id: id, modelId: modelId, modelName: modelName,
                tokensPerSecond: tokSec, promptTokens: promptTokens,
                generatedTokens: generatedTokens, latencyMs: latencyMs,
                memoryUsedMB: memoryMB, timestamp: Date(timeIntervalSince1970: timestamp)
            )
        }

        guard !allResults.isEmpty else {
            throw IntentError("No benchmark history available")
        }

        let best = allResults.max(by: { $0.tokensPerSecond < $1.tokensPerSecond })!
        let currentResults = allResults.filter { $0.modelId == current.id }

        var output = "Model Comparison: \(current.name) vs Best (\(best.modelName))\n\n"

        if !currentResults.isEmpty {
            let avgCurrent = currentResults.map { $0.tokensPerSecond }.reduce(0, +) / Double(currentResults.count)
            output += """
            \(current.name) (your model):
            • Runs: \(currentResults.count)
            • Avg Speed: \(String(format: "%.1f", avgCurrent)) tok/s
            
            Best Overall (\(best.modelName)):
            • Speed: \(String(format: "%.1f", best.tokensPerSecond)) tok/s
            
            Difference: \(String(format: "%.1f", best.tokensPerSecond - avgCurrent)) tok/s
            """
        } else {
            output += """
            \(current.name): No benchmarks yet
            Best Overall (\(best.modelName)): \(String(format: "%.1f", best.tokensPerSecond)) tok/s
            Run a benchmark on \(current.name) to compare!
            """
        }

        return .result(
            value: output,
            dialog: "Comparison complete.",
            view: CompareWithBestView(currentName: current.name, bestName: best.modelName, bestSpeed: best.tokensPerSecond, currentResults: currentResults)
        )
    }
}

@available(iOS 16.0, *)
struct CompareWithBestView: View {
    let currentName: String
    let bestName: String
    let bestSpeed: Double
    let currentResults: [JARVISBenchmarkEntity]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Model Comparison")
                .font(.headline)

            HStack(spacing: 16) {
                ComparisonColumn(
                    name: currentName,
                    speed: currentResults.isEmpty ? 0 : currentResults.map { $0.tokensPerSecond }.reduce(0, +) / Double(currentResults.count),
                    latency: currentResults.isEmpty ? 0 : currentResults.map { $0.latencyMs }.reduce(0, +) / Double(currentResults.count),
                    runs: currentResults.count,
                    isWinner: false
                )
                ComparisonColumn(
                    name: bestName,
                    speed: bestSpeed,
                    latency: 0,
                    runs: 1,
                    isWinner: true
                )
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
                if latency > 0 {
                    HStack {
                        Text("\(String(format: "%.0f", latency))")
                            .font(.title3.weight(.bold).monospaced())
                            .foregroundColor(.orange)
                        Text("ms latency")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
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

/// Shortcut to show benchmark history
@available(iOS 16.0, *)
struct ShowBenchmarksShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Show Benchmarks"
    static var description: LocalizedStringResource = "View recent benchmark results"

    static var phrases: [LocalizedStringResource] = [
        "Show benchmarks \(.applicationName)",
        "Benchmark history \(.applicationName)",
        "Performance history \(.applicationName)"
    ]

    static var intent: some AppIntent {
        GetBenchmarksIntent()
    }
}

/// Shortcut to export benchmarks
@available(iOS 16.0, *)
struct ExportBenchmarksShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Export Benchmarks"
    static var description: LocalizedStringResource = "Export benchmark history to file"

    static var phrases: [LocalizedStringResource] = [
        "Export benchmarks \(.applicationName)",
        "Save benchmarks \(.applicationName)",
        "Backup benchmarks \(.applicationName)"
    ]

    static var intent: some AppIntent {
        ExportBenchmarksIntent(format: .json)
    }
}

/// Shortcut to clear benchmark history
@available(iOS 16.0, *)
struct ClearBenchmarksShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Clear Benchmarks"
    static var description: LocalizedStringResource = "Clear all benchmark history"

    static var phrases: [LocalizedStringResource] = [
        "Clear benchmarks \(.applicationName)",
        "Reset benchmarks \(.applicationName)",
        "Delete benchmark history \(.applicationName)"
    ]

    static var intent: some AppIntent {
        ClearBenchmarksIntent()
    }
}

@available(iOS 16.0, *)
struct ClearBenchmarksIntent: AppIntent {
    static let title: LocalizedStringResource = "Clear Benchmarks"
    static let description = IntentDescription("Clear all benchmark history")

    @Parameter(title: "Confirm", description: "Type 'CLEAR' to confirm", default: "")
    var confirmation: String

    init() {}

    init(confirmation: String) {
        self.confirmation = confirmation
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard confirmation == "CLEAR" else {
            throw IntentError("Please type 'CLEAR' to confirm")
        }

        let defaults = UserDefaults(suiteName: "group.com.sanju.jarvis.agi") ?? .standard
        defaults.removeObject(forKey: "jarvis.benchmarks")

        return .result(
            value: "Benchmark history cleared",
            dialog: "All benchmark results deleted."
        )
    }
}

/// Shortcut to run benchmark and start Live Activity
@available(iOS 16.0, *)
struct BenchmarkWithLiveActivityShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Benchmark + Live"
    static var description: LocalizedStringResource = "Run benchmark with Live Activity on lock screen"

    static var phrases: [LocalizedStringResource] = [
        "Benchmark with live activity \(.applicationName)",
        "Live benchmark \(.applicationName)",
        "Lock screen benchmark \(.applicationName)"
    ]

    static var intent: some AppIntent {
        BenchmarkWithLiveActivityIntent()
    }
}

@available(iOS 16.0, *)
struct BenchmarkWithLiveActivityIntent: AppIntent {
    static let title: LocalizedStringResource = "Benchmark with Live Activity"
    static let description = IntentDescription("Run benchmark and show progress in Live Activity")

    @Parameter(title: "Tokens", default: 64)
    var tokens: Int

    @Parameter(title: "Runs", default: 3)
    var runs: Int

    init() {}

    init(tokens: Int = 64, runs: Int = 3) {
        self.tokens = tokens
        self.runs = runs
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let appState = await MainActor.run { AppState.shared }
        let inferenceManager = await MainActor.run { appState.inferenceManager }

        let model = await MainActor.run { appState.currentModel }
        guard let model else {
            throw IntentError("No model selected")
        }

        // Start Live Activity
        try await BenchmarkLiveActivityManager.shared.startActivity(
            benchmarkId: UUID().uuidString,
            modelName: model.name,
            modelId: model.id,
            targetTokens: tokens,
            totalRuns: runs
        )

        // Run benchmark (simplified - in reality would update Live Activity per token)
        var results: [Double] = []
        for run in 1...runs {
            if let tokSec = await inferenceManager.runBenchmark(tokens: tokens) {
                results.append(tokSec)
            }
            // Update Live Activity with progress
            await BenchmarkLiveActivityManager.shared.updateProgress(
                phase: .decoding,
                progress: Double(run) / Double(runs),
                tokensGenerated: run * tokens,
                currentTokSec: results.last ?? 0,
                peakTokSec: results.max() ?? 0,
                avgTokSec: results.reduce(0, +) / Double(results.count),
                currentLatency: await MainActor.run { inferenceManager.inferenceLatencyMs },
                avgLatency: await MainActor.run { inferenceManager.inferenceLatencyMs },
                memoryMB: 0,
                peakMemoryMB: 0,
                thermalState: .nominal,
                cpuUsage: 0,
                gpuUsage: 0,
                runNumber: run,
                elapsedSeconds: run * 10,
                estimatedRemaining: (runs - run) * 10
            )
            if run < runs {
                try await Task.sleep(nanoseconds: 500_000_000)
            }
        }

        await BenchmarkLiveActivityManager.shared.complete()

        let avgTokSec = results.isEmpty ? 0 : results.reduce(0, +) / Double(results.count)
        return .result(
            value: "Benchmark with Live Activity complete: \(String(format: "%.1f", avgTokSec)) tok/s",
            dialog: "Benchmark complete. \(String(format: "%.1f", avgTokSec)) tok/s"
        )
    }
}
