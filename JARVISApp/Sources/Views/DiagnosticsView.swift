import SwiftUI
#if os(iOS)
import UIKit
#endif

/// System diagnostics: model status, MCP connection, network, inference latency.
struct DiagnosticsView: View {
    @EnvironmentObject var appState: AppState
    @State private var report: DiagnosticsReport?
    @State private var isRunning = false

    private let deviceModel: String
    private let iOSVersion: String

    init() {
        #if os(iOS)
        self.deviceModel = UIDevice.current.model
        self.iOSVersion = UIDevice.current.systemVersion
        #else
        self.deviceModel = "macOS"
        self.iOSVersion = "N/A"
        #endif
    }

    var body: some View {
        List {
            Section("Device") {
                DiagnosticsMetricRow(label: "Model", value: deviceModel)
                DiagnosticsMetricRow(label: "iOS Version", value: iOSVersion)
                DiagnosticsMetricRow(label: "Interface", value: appState.networkMonitor.interfaceType.rawValue)
                DiagnosticsMetricRow(label: "Online", value: appState.isOnline ? "Yes" : "No")
            }

            Section("Local Inference") {
                DiagnosticsMetricRow(label: "Model Loaded",
                             value: appState.inferenceManager.isModelLoaded ? "Yes" : "No")
                DiagnosticsMetricRow(label: "Current Model",
                             value: appState.currentModel?.name ?? "None")
                DiagnosticsMetricRow(
                    label: "First-token latency",
                    value: appState.inferenceManager.inferenceLatencyMs > 0
                        ? String(format: "%.1f ms", appState.inferenceManager.inferenceLatencyMs)
                        : "Not measured yet"
                )
            }

            Section("MCP Connection") {
                DiagnosticsMetricRow(label: "Connected",
                             value: appState.mcpConnected ? "Yes" : "No")
                if let error = appState.mcpError {
                    DiagnosticsMetricRow(label: "Error", value: error)
                        .foregroundColor(.orange)
                }
                DiagnosticsMetricRow(label: "Server URL",
                             value: appState.mcpClient.serverURL ?? "Not connected")
            }

            Section("Actions") {
                Button("Run Diagnostics") {
                    isRunning = true
                    Task {
                        report = await appState.inferenceManager.runDiagnostics()
                        isRunning = false
                    }
                }
                .disabled(isRunning)

                if isRunning {
                    ProgressView()
                }

                if let report = report {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Last Report")
                            .font(.headline)
                        DiagnosticsMetricRow(label: "Timestamp", value: dateFormatter.string(from: report.timestamp))
                        DiagnosticsMetricRow(label: "Device RAM (MB)", value: String(format: "%.0f", report.memoryUsageMB))
                        DiagnosticsMetricRow(label: "Disk Free (MB)", value: String(format: "%.0f", report.diskFreeMB))
                        DiagnosticsMetricRow(label: "Tailscale", value: report.tailscaleConnected ? "Yes" : "No")
                        DiagnosticsMetricRow(label: "MCP", value: report.mcpConnected ? "Yes" : "No")
                        DiagnosticsMetricRow(label: "Local Model", value: report.localModelLoaded ? "Yes" : "No")
                        DiagnosticsMetricRow(
                            label: "First-token latency",
                            value: report.inferenceLatencyMs > 0
                                ? String(format: "%.1f ms", report.inferenceLatencyMs)
                                : "Not measured yet"
                        )
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .navigationTitle("Diagnostics")
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
    }

    private var dateFormatter: DateFormatter {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .medium
        return f
    }
}

struct DiagnosticsMetricRow: View {
    let label: String
    let value: String
    var foreground: Color? = nil

    init(label: String, value: String, foreground: Color? = nil) {
        self.label = label
        self.value = value
        self.foreground = foreground
    }


    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .foregroundColor(foreground ?? .secondary)
                .font(.subheadline)
                .fontWeight(.medium)
                .multilineTextAlignment(.trailing)
        }
    }
}
