//
//  BenchmarkLiveActivity.swift
//  JARVISApp
//
//  Live Activity for 30-second benchmark runs showing PP, TG, memory, thermal.
//

import ActivityKit
import SwiftUI
import AppIntents

// MARK: - Live Activity Attributes

struct BenchmarkLiveActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var modelName: String
        var modelId: String
        var phase: BenchmarkPhase
        var progress: Double // 0.0 to 1.0
        var tokensGenerated: Int
        var targetTokens: Int
        var currentTokensPerSecond: Double
        var peakTokensPerSecond: Double
        var avgTokensPerSecond: Double
        var currentLatencyMs: Double
        var avgLatencyMs: Double
        var memoryUsedMB: Double
        var peakMemoryMB: Double
        var thermalState: ThermalState
        var cpuUsagePercent: Double
        var gpuUsagePercent: Double
        var runNumber: Int
        var totalRuns: Int
        var elapsedSeconds: Int
        var estimatedRemainingSeconds: Int
        var isComplete: Bool
        var errorMessage: String?
    }

    enum BenchmarkPhase: String, Codable, CaseIterable, Sendable {
        case warmingUp = "warmingUp"
        case prefill = "prefill"
        case decoding = "decoding"
        case coolingDown = "coolingDown"
        case complete = "complete"
    }

    enum ThermalState: String, Codable, CaseIterable, Sendable {
        case nominal = "nominal"
        case fair = "fair"
        case serious = "serious"
        case critical = "critical"

        var color: Color {
            switch self {
            case .nominal: return .green
            case .fair: return .yellow
            case .serious: return .orange
            case .critical: return .red
            }
        }

        var icon: String {
            switch self {
            case .nominal: return "thermometer.low"
            case .fair: return "thermometer.medium"
            case .serious: return "thermometer.high"
            case .critical: return "thermometer.sun.fill"
            }
        }
    }

    let benchmarkId: String
    let modelName: String
    let modelId: String
    let targetTokens: Int
    let totalRuns: Int
    let startTime: Date
}

// MARK: - Live Activity View

struct BenchmarkLiveActivityView: View {
    let context: ActivityViewContext<BenchmarkLiveActivityAttributes>

    var body: some View {
        let state = context.state
        let attributes = context.attributes

        VStack(spacing: 0) {
            // Header
            HStack {
                Image(systemName: phaseIcon(for: state.phase))
                    .foregroundColor(phaseColor(for: state.phase))
                    .symbolEffect(.pulse, options: .repeating, value: state.phase == .decoding)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Benchmark: \(state.modelName)")
                        .font(.headline.weight(.semibold))
                    Text("Run \(state.runNumber) of \(state.totalRuns)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                // Phase badge
                HStack(spacing: 4) {
                    Circle()
                        .fill(phaseColor(for: state.phase))
                        .frame(width: 6, height: 6)
                    Text(phaseLabel(for: state.phase))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 8)

            // Progress bar
            VStack(spacing: 6) {
                HStack {
                    Text("\(Int(state.progress * 100))%")
                        .font(.title3.weight(.bold).monospaced())
                        .foregroundColor(.primary)
                    Spacer()
                    Text("\(state.tokensGenerated)/\(state.targetTokens) tokens")
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.gray.opacity(0.2))
                            .frame(height: 10)
                        RoundedRectangle(cornerRadius: 6)
                            .fill(phaseGradient(for: state.phase))
                            .frame(width: geo.size.width * CGFloat(state.progress), height: 10)
                            .animation(.easeInOut(duration: 0.2), value: state.progress)
                    }
                }
                .frame(height: 10)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            // Main metrics row
            HStack(spacing: 8) {
                MetricTile(
                    label: "Current",
                    value: String(format: "%.1f", state.currentTokensPerSecond),
                    unit: "tok/s",
                    color: .teal,
                    trend: state.currentTokensPerSecond > state.avgTokensPerSecond ? .up : .neutral
                )
                MetricTile(
                    label: "Peak",
                    value: String(format: "%.1f", state.peakTokensPerSecond),
                    unit: "tok/s",
                    color: .green,
                    trend: .neutral
                )
                MetricTile(
                    label: "Avg",
                    value: String(format: "%.1f", state.avgTokensPerSecond),
                    unit: "tok/s",
                    color: .cyan,
                    trend: .neutral
                )
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            // Latency & Memory row
            HStack(spacing: 8) {
                MetricTile(
                    label: "Latency",
                    value: String(format: "%.0f", state.currentLatencyMs),
                    unit: "ms",
                    color: .orange,
                    trend: state.currentLatencyMs > state.avgLatencyMs ? .down : .up
                )
                MetricTile(
                    label: "Memory",
                    value: String(format: "%.0f", state.memoryUsedMB),
                    unit: "MB",
                    color: .purple,
                    trend: .neutral
                )
                MetricTile(
                    label: "Thermal",
                    value: state.thermalState.rawValue.capitalized,
                    unit: "",
                    color: state.thermalState.color,
                    trend: .neutral
                )
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            // CPU/GPU usage
            HStack(spacing: 16) {
                UsageBar(label: "CPU", usage: state.cpuUsagePercent, color: .blue)
                UsageBar(label: "GPU", usage: state.gpuUsagePercent, color: .green)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            // Timing
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Elapsed")
                        .font(.caption2)
                        .foregroundColor(.tertiary)
                    Text("\(state.elapsedSeconds)s")
                        .font(.caption.monospaced().weight(.medium))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Remaining")
                        .font(.caption2)
                        .foregroundColor(.tertiary)
                    Text("~\(state.estimatedRemainingSeconds)s")
                        .font(.caption.monospaced().weight(.medium))
                        .foregroundColor(.orange)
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

    private func phaseIcon(for phase: ContentState.BenchmarkPhase) -> String {
        switch phase {
        case .warmingUp: return "flame.fill"
        case .prefill: return "arrow.right.circle.fill"
        case .decoding: return "speedometer"
        case .coolingDown: return "snowflake"
        case .complete: return "checkmark.circle.fill"
        }
    }

    private func phaseColor(for phase: ContentState.BenchmarkPhase) -> Color {
        switch phase {
        case .warmingUp: return .orange
        case .prefill: return .blue
        case .decoding: return .green
        case .coolingDown: return .cyan
        case .complete: return .green
        }
    }

    private func phaseLabel(for phase: ContentState.BenchmarkPhase) -> String {
        switch phase {
        case .warmingUp: return "Warming Up"
        case .prefill: return "Prefill"
        case .decoding: return "Decoding"
        case .coolingDown: return "Cooling"
        case .complete: return "Complete"
        }
    }

    private func phaseGradient(for phase: ContentState.BenchmarkPhase) -> LinearGradient {
        switch phase {
        case .warmingUp:
            return LinearGradient(colors: [.orange, .red], startPoint: .leading, endPoint: .trailing)
        case .prefill:
            return LinearGradient(colors: [.blue, .purple], startPoint: .leading, endPoint: .trailing)
        case .decoding:
            return LinearGradient(colors: [.green, .teal, .cyan], startPoint: .leading, endPoint: .trailing)
        case .coolingDown:
            return LinearGradient(colors: [.cyan, .blue], startPoint: .leading, endPoint: .trailing)
        case .complete:
            return LinearGradient(colors: [.green, .mint], startPoint: .leading, endPoint: .trailing)
        }
    }
}

// MARK: - Compact View (Dynamic Island)

struct BenchmarkLiveActivityCompactView: View {
    let context: ActivityViewContext<BenchmarkLiveActivityAttributes>

    var body: some View {
        let state = context.state

        HStack(spacing: 8) {
            Image(systemName: phaseIcon(for: state.phase))
                .foregroundStyle(phaseColor(for: state.phase))

            VStack(alignment: .leading, spacing: 2) {
                Text(state.modelName)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                Text("\(Int(state.progress * 100))% • \(String(format: "%.1f", state.currentTokensPerSecond)) tok/s")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if state.phase == .decoding {
                Text("\(String(format: "%.1f", state.currentTokensPerSecond))")
                    .font(.caption2.monospaced().weight(.bold))
                    .foregroundStyle(.green)
            }
        }
    }

    private func phaseIcon(for phase: BenchmarkLiveActivityAttributes.ContentState.BenchmarkPhase) -> String {
        switch phase {
        case .decoding: return "speedometer"
        case .complete: return "checkmark.circle.fill"
        default: return "timer"
        }
    }

    private func phaseColor(for phase: BenchmarkLiveActivityAttributes.ContentState.BenchmarkPhase) -> Color {
        switch phase {
        case .decoding: return .green
        case .complete: return .green
        default: return .orange
        }
    }
}

// MARK: - Minimal View (Lock Screen)

struct BenchmarkLiveActivityMinimalView: View {
    let context: ActivityViewContext<BenchmarkLiveActivityAttributes>

    var body: some View {
        let state = context.state

        HStack(spacing: 8) {
            Image(systemName: phaseIcon(for: state.phase))
                .foregroundStyle(phaseColor(for: state.phase))

            VStack(alignment: .leading, spacing: 2) {
                Text("\(Int(state.progress * 100))%")
                    .font(.system(.title3, design: .rounded).weight(.bold))
                Text("\(String(format: "%.1f", state.currentTokensPerSecond)) tok/s")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text("Run \(state.runNumber)/\(state.totalRuns)")
                .font(.caption2.monospaced())
                .foregroundStyle(.tertiary)
        }
    }

    private func phaseIcon(for phase: BenchmarkLiveActivityAttributes.ContentState.BenchmarkPhase) -> String {
        switch phase {
        case .decoding: return "speedometer"
        case .complete: return "checkmark.circle.fill"
        default: return "timer"
        }
    }

    private func phaseColor(for phase: BenchmarkLiveActivityAttributes.ContentState.BenchmarkPhase) -> Color {
        switch phase {
        case .decoding: return .green
        case .complete: return .green
        default: return .orange
        }
    }
}

// MARK: - Helper Views

struct MetricTile: View {
    let label: String
    let value: String
    let unit: String
    let color: Color
    let trend: Trend

    enum Trend { case up, down, neutral }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 2) {
                Text(label)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                if trend != .neutral {
                    Image(systemName: trend == .up ? "arrow.up" : "arrow.down")
                        .font(.system(size: 8))
                        .foregroundColor(trend == .up ? .green : .red)
                }
            }

            HStack(spacing: 2) {
                Text(value)
                    .font(.caption.weight(.bold).monospaced())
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

struct UsageBar: View {
    let label: String
    let usage: Double // 0-100
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text(label)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(Int(usage))%")
                    .font(.caption2.monospaced())
                    .foregroundColor(color)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.gray.opacity(0.2))
                        .frame(height: 6)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(color)
                        .frame(width: geo.size.width * CGFloat(usage / 100), height: 6)
                }
            }
            .frame(height: 6)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Live Activity Manager

@MainActor
class BenchmarkLiveActivityManager: ObservableObject {
    static let shared = BenchmarkLiveActivityManager()

    private var currentActivity: Activity<BenchmarkLiveActivityAttributes>?

    private init() {}

    func startActivity(
        benchmarkId: String,
        modelName: String,
        modelId: String,
        targetTokens: Int,
        totalRuns: Int
    ) async throws {
        let attributes = BenchmarkLiveActivityAttributes(
            benchmarkId: benchmarkId,
            modelName: modelName,
            modelId: modelId,
            targetTokens: targetTokens,
            totalRuns: totalRuns,
            startTime: Date()
        )

        let initialState = BenchmarkLiveActivityAttributes.ContentState(
            modelName: modelName,
            modelId: modelId,
            phase: .warmingUp,
            progress: 0,
            tokensGenerated: 0,
            targetTokens: targetTokens,
            currentTokensPerSecond: 0,
            peakTokensPerSecond: 0,
            avgTokensPerSecond: 0,
            currentLatencyMs: 0,
            avgLatencyMs: 0,
            memoryUsedMB: 0,
            peakMemoryMB: 0,
            thermalState: .nominal,
            cpuUsagePercent: 0,
            gpuUsagePercent: 0,
            runNumber: 1,
            totalRuns: totalRuns,
            elapsedSeconds: 0,
            estimatedRemainingSeconds: 0,
            isComplete: false,
            errorMessage: nil
        )

        let activity = try await Activity<BenchmarkLiveActivityAttributes>.request(
            attributes: attributes,
            contentState: initialState,
            pushType: .none
        )

        currentActivity = activity
    }

    func updateProgress(
        phase: BenchmarkLiveActivityAttributes.ContentState.BenchmarkPhase,
        progress: Double,
        tokensGenerated: Int,
        currentTokSec: Double,
        peakTokSec: Double,
        avgTokSec: Double,
        currentLatency: Double,
        avgLatency: Double,
        memoryMB: Double,
        peakMemoryMB: Double,
        thermalState: BenchmarkLiveActivityAttributes.ContentState.ThermalState,
        cpuUsage: Double,
        gpuUsage: Double,
        runNumber: Int,
        elapsedSeconds: Int,
        estimatedRemaining: Int
    ) async {
        guard let activity = currentActivity else { return }

        let newState = BenchmarkLiveActivityAttributes.ContentState(
            modelName: activity.attributes.modelName,
            modelId: activity.attributes.modelId,
            phase: phase,
            progress: progress,
            tokensGenerated: tokensGenerated,
            targetTokens: activity.attributes.targetTokens,
            currentTokensPerSecond: currentTokSec,
            peakTokensPerSecond: peakTokSec,
            avgTokensPerSecond: avgTokSec,
            currentLatencyMs: currentLatency,
            avgLatencyMs: avgLatency,
            memoryUsedMB: memoryMB,
            peakMemoryMB: peakMemoryMB,
            thermalState: thermalState,
            cpuUsagePercent: cpuUsage,
            gpuUsagePercent: gpuUsage,
            runNumber: runNumber,
            totalRuns: activity.attributes.totalRuns,
            elapsedSeconds: elapsedSeconds,
            estimatedRemainingSeconds: estimatedRemaining,
            isComplete: phase == .complete,
            errorMessage: nil
        )

        await activity.update(using: newState)
    }

    func complete() async {
        await endActivity(isComplete: true)
    }

    func fail(error: String) async {
        await endActivity(isComplete: false, errorMessage: error)
    }

    private func endActivity(isComplete: Bool, errorMessage: String? = nil) async {
        guard let activity = currentActivity else { return }

        let finalState = BenchmarkLiveActivityAttributes.ContentState(
            modelName: activity.attributes.modelName,
            modelId: activity.attributes.modelId,
            phase: isComplete ? .complete : .decoding,
            progress: isComplete ? 1.0 : activity.contentState.progress,
            tokensGenerated: activity.contentState.tokensGenerated,
            targetTokens: activity.attributes.targetTokens,
            currentTokensPerSecond: activity.contentState.currentTokensPerSecond,
            peakTokensPerSecond: activity.contentState.peakTokensPerSecond,
            avgTokensPerSecond: activity.contentState.avgTokensPerSecond,
            currentLatencyMs: activity.contentState.currentLatencyMs,
            avgLatencyMs: activity.contentState.avgLatencyMs,
            memoryUsedMB: activity.contentState.memoryUsedMB,
            peakMemoryMB: activity.contentState.peakMemoryMB,
            thermalState: activity.contentState.thermalState,
            cpuUsagePercent: activity.contentState.cpuUsagePercent,
            gpuUsagePercent: activity.contentState.gpuUsagePercent,
            runNumber: activity.contentState.runNumber,
            totalRuns: activity.attributes.totalRuns,
            elapsedSeconds: activity.contentState.elapsedSeconds,
            estimatedRemainingSeconds: 0,
            isComplete: true,
            errorMessage: errorMessage
        )

        await activity.end(using: finalState, dismissalPolicy: .after(Date().addingTimeInterval(60)))
        currentActivity = nil
    }
}

// MARK: - App Intents

struct StartBenchmarkLiveActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Benchmark Live Activity"
    static var description: IntentDescription = "Start a Live Activity for benchmark"

    @Parameter(title: "Benchmark ID")
    var benchmarkId: String

    @Parameter(title: "Model Name")
    var modelName: String

    @Parameter(title: "Model ID")
    var modelId: String

    @Parameter(title: "Target Tokens")
    var targetTokens: Int

    @Parameter(title: "Total Runs")
    var totalRuns: Int

    func perform() async throws -> some IntentResult {
        try await BenchmarkLiveActivityManager.shared.startActivity(
            benchmarkId: benchmarkId,
            modelName: modelName,
            modelId: modelId,
            targetTokens: targetTokens,
            totalRuns: totalRuns
        )
        return .result(dialog: "Started benchmark Live Activity for \(modelName)")
    }
}

struct UpdateBenchmarkLiveActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "Update Benchmark Live Activity"
    static var description: IntentDescription = "Update benchmark progress"

    @Parameter(title: "Phase")
    var phase: String

    @Parameter(title: "Progress (0-1)")
    var progress: Double

    @Parameter(title: "Tokens Generated")
    var tokensGenerated: Int

    @Parameter(title: "Current tok/s")
    var currentTokSec: Double

    @Parameter(title: "Peak tok/s")
    var peakTokSec: Double

    @Parameter(title: "Avg tok/s")
    var avgTokSec: Double

    @Parameter(title: "Current Latency (ms)")
    var currentLatency: Double

    @Parameter(title: "Avg Latency (ms)")
    var avgLatency: Double

    @Parameter(title: "Memory (MB)")
    var memoryMB: Double

    @Parameter(title: "Peak Memory (MB)")
    var peakMemoryMB: Double

    @Parameter(title: "Thermal State")
    var thermalState: String

    @Parameter(title: "CPU Usage %")
    var cpuUsage: Double

    @Parameter(title: "GPU Usage %")
    var gpuUsage: Double

    @Parameter(title: "Run Number")
    var runNumber: Int

    @Parameter(title: "Elapsed (seconds)")
    var elapsedSeconds: Int

    @Parameter(title: "Estimated Remaining (seconds)")
    var estimatedRemaining: Int

    func perform() async throws -> some IntentResult {
        let benchmarkPhase = BenchmarkLiveActivityAttributes.ContentState.BenchmarkPhase(rawValue: phase) ?? .decoding
        let thermal = BenchmarkLiveActivityAttributes.ContentState.ThermalState(rawValue: thermalState) ?? .nominal

        await BenchmarkLiveActivityManager.shared.updateProgress(
            phase: benchmarkPhase,
            progress: progress,
            tokensGenerated: tokensGenerated,
            currentTokSec: currentTokSec,
            peakTokSec: peakTokSec,
            avgTokSec: avgTokSec,
            currentLatency: currentLatency,
            avgLatency: avgLatency,
            memoryMB: memoryMB,
            peakMemoryMB: peakMemoryMB,
            thermalState: thermal,
            cpuUsage: cpuUsage,
            gpuUsage: gpuUsage,
            runNumber: runNumber,
            elapsedSeconds: elapsedSeconds,
            estimatedRemaining: estimatedRemaining
        )
        return .result(dialog: "Updated benchmark Live Activity")
    }
}

struct EndBenchmarkLiveActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "End Benchmark Live Activity"
    static var description: IntentDescription = "End the benchmark Live Activity"

    @Parameter(title: "Success")
    var success: Bool

    @Parameter(title: "Error Message")
    var errorMessage: String?

    func perform() async throws -> some IntentResult {
        if success {
            await BenchmarkLiveActivityManager.shared.complete()
        } else {
            await BenchmarkLiveActivityManager.shared.fail(error: errorMessage ?? "Benchmark failed")
        }
        return .result(dialog: success ? "Benchmark completed" : "Benchmark failed")
    }
}
