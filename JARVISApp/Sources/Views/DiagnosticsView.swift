//
//  DiagnosticsView.swift
//  JARVISApp
//
//  System diagnostics: model status, MCP connection, network, inference latency.
//  Runs real on-device measurements and displays the report.
//

import SwiftUI
#if os(iOS)
import UIKit
#endif

struct DiagnosticsView: View {
    @EnvironmentObject var appState: AppState
    @State private var report: DiagnosticsReport?
    @State private var isRunning = false

    var body: some View {
        List {
            Section("Device") {
                DiagnosticsRow(label: "Model", value: hardwareIdentifier())
                DiagnosticsRow(label: "iOS Version", value: iOSVersion())
                DiagnosticsRow(label: "Interface", value: appState.networkMonitor.interfaceType.rawValue)
                DiagnosticsRow(label: "Online", value: appState.isOnline ? "Yes" : "No")
            }

            Section("Local Inference") {
                DiagnosticsRow(label: "Model Loaded",
                             value: appState.inferenceManager.isModelLoaded ? "Yes" : "No")
                DiagnosticsRow(label: "Current Model",
                             value: appState.currentModel?.name ?? "None")
                DiagnosticsRow(label: "Runtime Context",
                             value: appState.inferenceManager.runtimeInfo != nil ? "\(appState.inferenceManager.runtimeInfo!.contextLength) tokens" : "—")
                DiagnosticsRow(label: "Latency",
                             value: String(format: "%.1f ms", appState.inferenceManager.inferenceLatencyMs))
            }

            Section("MCP Connection") {
                DiagnosticsRow(label: "Connected",
                             value: appState.mcpConnected ? "Yes" : "No")
                if let error = appState.mcpError, !error.isEmpty {
                    DiagnosticsRow(label: "Error", value: error)
                        .foregroundColor(Color.jarvisAmber)
                }
                DiagnosticsRow(label: "Server URL",
                             value: appState.mcpClient.serverURL ?? "Not connected")
                DiagnosticsRow(label: "Tools Available",
                             value: "\(appState.mcpClient.availableTools.count)")
            }

            Section("Actions") {
                Button {
                    isRunning = true
                    Task {
                        report = await appState.inferenceManager.runDiagnostics()
                        isRunning = false
                    }
                } label: {
                    HStack {
                        if isRunning {
                            ProgressView()
                                .scaleEffect(0.8)
                                .tint(Color.jarvisCyan)
                        } else {
                            Image(systemName: "stethoscope")
                        }
                        Text(isRunning ? "Running Diagnostics…" : "Run Diagnostics")
                    }
                }
                .disabled(isRunning)

                if let report = report {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Last Report")
                            .font(JARVISFont.headline)
                            .foregroundColor(Color.jarvisTextPrimary)
                        DiagnosticsRow(label: "Timestamp", value: dateFormatter.string(from: report.timestamp))
                        DiagnosticsRow(label: "Memory (MB)", value: String(format: "%.0f", report.memoryUsageMB))
                        DiagnosticsRow(label: "Disk Free (MB)", value: String(format: "%.0f", report.diskFreeMB))
                        DiagnosticsRow(label: "Tailscale", value: report.tailscaleConnected ? "Yes" : "No")
                        DiagnosticsRow(label: "MCP", value: report.mcpConnected ? "Yes" : "No")
                        DiagnosticsRow(label: "Local Model", value: report.localModelLoaded ? "Yes" : "No")
                        DiagnosticsRow(label: "Inference Latency", value: String(format: "%.1f ms", report.inferenceLatencyMs))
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

    private func hardwareIdentifier() -> String {
        #if os(iOS)
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        let identifier = mirror.children.reduce(into: "") { partialResult, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            partialResult.append(Character(UnicodeScalar(UInt8(value))))
        }
        return identifier.isEmpty ? "iPhone" : identifier
        #else
        return "Mac"
        #endif
    }

    private func iOSVersion() -> String {
        #if os(iOS)
        return UIDevice.current.systemVersion
        #else
        return ProcessInfo.processInfo.operatingSystemVersionString
        #endif
    }

    private var dateFormatter: DateFormatter {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .medium
        return f
    }
}

struct DiagnosticsRow: View {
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
                .font(JARVISFont.body)
                .foregroundColor(Color.jarvisTextPrimary)
            Spacer()
            Text(value)
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .foregroundColor(foreground ?? Color.jarvisTextSecondary)
                .multilineTextAlignment(.trailing)
        }
    }
}