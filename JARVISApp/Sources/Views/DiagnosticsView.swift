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
                DiagnosticRow(label: "iOS Version", value: iOSVersion)
                DiagnosticRow(label: "Interface", value: appState.networkMonitor.interfaceType.rawValue)
                DiagnosticRow(label: "Online", value: appState.isOnline ? "Yes" : "No")
            }

            Section("Local Inference") {
                DiagnosticRow(label: "Model Loaded",
                             value: appState.inferenceManager.isModelLoaded ? "Yes" : "No")
                DiagnosticRow(label: "Current Model",
                             value: appState.currentModel?.name ?? "None")
                DiagnosticRow(label: "Latency",
                             value: String(format: "%.1f ms", appState.inferenceManager.inferenceLatencyMs))
            }

            Section("MCP Connection") {
                DiagnosticRow(label: "Connected",
                             value: appState.mcpConnected ? "Yes" : "No")
                if let error = appState.mcpError {
                    DiagnosticRow(label: "Error", value: error)
                        .foregroundColor(.orange)
                }
                DiagnosticRow(label: "Server URL",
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
                        DiagnosticRow(label: "Timestamp", value: report.timestamp, formatter: dateFormatter)
                        DiagnosticRow(label: "Memory (MB)", value: String(format: "%.0f", report.memoryUsageMB))
                        DiagnosticRow(label: "Disk Free (MB)", value: String(format: "%.0f", report.diskFreeMB))
                        DiagnosticRow(label: "Tailscale", value: report.tailscaleConnected ? "Yes" : "No")
                        DiagnosticRow(label: "MCP", value: report.mcpConnected ? "Yes" : "No")
                        DiagnosticRow(label: "Local Model", value: report.localModelLoaded ? "Yes" : "No")
                        DiagnosticRow(label: "Inference Latency", value: String(format: "%.1f ms", report.inferenceLatencyMs))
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

    init<T>(label: String, value: T, formatter: DateFormatter? = nil, foreground: Color? = nil) {
        self.label = label
        if let formatter = formatter {
            self.value = formatter.string(from: value as! Date)
        } else {
            self.value = "\(value)"
        }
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
