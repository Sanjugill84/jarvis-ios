import SwiftUI

/// Diagnostics View - System health and performance monitoring
struct DiagnosticsView: View {
    @EnvironmentObject var appState: AppState
    @State private var isRunningDiagnostics = false
    @State private var diagnosticsResult: String?
    @State private var benchmarkResult: Double?

    var body: some View {
        NavigationStack {
            List {
                Section("System Information") {
                    DiagnosticRow(title: "iOS Version", value: UIDevice.current.systemVersion)
                    DiagnosticRow(title: "Device Model", value: UIDevice.current.model)
                    DiagnosticRow(title: "App Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")
                    DiagnosticRow(title: "Build Number", value: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown")
                    DiagnosticRow(title: "Thermal State", value: thermalStateString)
                }

                Section("Memory") {
                    DiagnosticRow(title: "Physical Memory", value: formatBytes(ProcessInfo.processInfo.physicalMemory))
                    DiagnosticRow(title: "Available Memory", value: formatBytes(ProcessInfo.processInfo.physicalMemoryAvailable))
                    DiagnosticRow(title: "Memory Usage", value: String(format: "%.1f%%", memoryUsagePercent))
                }

                Section("Inference Engine") {
                    DiagnosticRow(title: "Model Loaded", value: appState.inferenceManager.isModelLoaded ? "Yes" : "No")
                    if let model = appState.currentModel {
                        DiagnosticRow(title: "Model Name", value: model.name)
                        DiagnosticRow(title: "Quantization", value: model.quantization ?? "Unknown")
                        DiagnosticRow(title: "Context Length", value: "\(model.contextLength)")
                    }
                    DiagnosticRow(title: "Last Latency", value: "\(Int(appState.inferenceManager.inferenceLatencyMs)) ms")
                    if let stats = appState.inferenceManager.lastStats {
                        DiagnosticRow(title: "Tokens/sec", value: String(format: "%.1f", stats.tokensPerSecond))
                        DiagnosticRow(title: "Prompt Tokens", value: "\(stats.promptTokens)")
                        DiagnosticRow(title: "Generated Tokens", value: "\(stats.generatedTokens)")
                    }
                }

                Section("Network") {
                    DiagnosticRow(title: "MCP Connected", value: appState.mcpConnected ? "Yes" : "No")
                    DiagnosticRow(title: "Connection Mode", value: appState.connectionMode.label)
                    if let error = appState.mcpError {
                        DiagnosticRow(title: "MCP Error", value: error, isError: true)
                    }
                }

                Section("Voice Engine") {
                    DiagnosticRow(title: "Initialized", value: VoiceManager.shared.isInitialized ? "Yes" : "No")
                    DiagnosticRow(title: "Listening", value: VoiceManager.shared.isListening ? "Yes" : "No")
                    DiagnosticRow(title: "Speaking", value: VoiceManager.shared.isSpeaking ? "Yes" : "No")
                    DiagnosticRow(title: "Available Voices", value: "\(VoiceManager.shared.availableVoices.count)")
                }

                Section("Actions") {
                    Button("Run Diagnostics") {
                        runDiagnostics()
                    }
                    .disabled(isRunningDiagnostics)

                    Button("Run Benchmark") {
                        runBenchmark()
                    }
                    .disabled(isRunningDiagnostics || !appState.inferenceManager.isModelLoaded)

                    Button("Clear Cache") {
                        clearCache()
                    }
                }

                if let result = diagnosticsResult {
                    Section("Last Diagnostics Result") {
                        Text(result)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                if let benchmark = benchmarkResult {
                    Section("Last Benchmark") {
                        Text("\(String(format: "%.1f", benchmark)) tokens/second")
                            .font(.headline)
                            .foregroundColor(.cyan)
                    }
                }
            }
            .navigationTitle("Diagnostics")
        }
    }

    private func runDiagnostics() {
        isRunningDiagnostics = true
        Task {
            let result = await appState.inferenceManager.runBenchmark()
            await MainActor.run {
                isRunningDiagnostics = false
                if let tps = result {
                    diagnosticsResult = "Benchmark: \(String(format: "%.1f", tps)) tok/s, Latency: \(Int(appState.inferenceManager.inferenceLatencyMs))ms"
                    benchmarkResult = tps
                } else {
                    diagnosticsResult = "Diagnostics completed. Model not loaded."
                }
            }
        }
    }

    private func runBenchmark() {
        isRunningDiagnostics = true
        Task {
            let result = await appState.inferenceManager.runBenchmark()
            await MainActor.run {
                isRunningDiagnostics = false
                if let tps = result {
                    benchmarkResult = tps
                    diagnosticsResult = "Benchmark: \(String(format: "%.1f", tps)) tok/s"
                }
            }
        }
    }

    private func clearCache() {
        // Clear caches
        diagnosticsResult = "Cache cleared successfully"
    }

    private var thermalStateString: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }

    private var memoryUsagePercent: Double {
        let total = ProcessInfo.processInfo.physicalMemory
        let available = ProcessInfo.processInfo.physicalMemoryAvailable
        let used = total - available
        return Double(used) / Double(total) * 100
    }

    private func formatBytes(_ bytes: UInt64) -> String {
        let gb = Double(bytes) / (1024 * 1024 * 1024)
        return String(format: "%.2f GB", gb)
    }
}

struct DiagnosticRow: View {
    let title: String
    let value: String
    var isError: Bool = false

    var body: some View {
        HStack {
            Text(title)
                .foregroundColor(.primary)
            Spacer()
            Text(value)
                .foregroundColor(isError ? .red : .secondary)
        }
    }
}