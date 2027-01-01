//
//  DebugSettingsView.swift
//  JARVISApp
//
//  Developer debugging: logs, performance overlay, hot reload, inspectors.
//

import SwiftUI
import os.log

/// Developer debugging and diagnostic settings.
@MainActor
struct DebugSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var appState: AppState
    
    @AppStorage("debug.showLogs") private var showDebugLogs = false
    @AppStorage("debug.showPerformance") private var showPerformanceOverlay = false
    @AppStorage("debug.enableHotReload") private var enableHotReload = false
    @AppStorage("debug.logLevel") private var logLevel = "info"
    @AppStorage("debug.logToFile") private var logToFile = true
    @AppStorage("debug.maxLogSize") private var maxLogSize = 10 // MB
    @AppStorage("debug.showMemoryWarnings") private var showMemoryWarnings = true
    @AppStorage("debug.simulateMemoryPressure") private var simulateMemoryPressure = false
    @AppStorage("debug.enableMetalValidation") private var enableMetalValidation = false
    @AppStorage("debug.showTouchIndicators") private var showTouchIndicators = false
    @AppStorage("debug.slowAnimations") private var slowAnimations = false
    @AppStorage("debug.colorBlendedLayers") private var colorBlendedLayers = false
    @AppStorage("debug.colorMisalignedImages") private var colorMisalignedImages = false
    @AppStorage("debug.showFPS") private var showFPS = false
    @AppStorage("debug.showGPUMemory") private var showGPUMemory = false
    @AppStorage("debug.showANRWarnings") private var showANRWarnings = true
    
    @State private var logs: [LogEntry] = []
    @State private var isShowingLogs = false
    @State private var performanceMetrics = PerformanceMetrics()
    @State private var selectedLogLevel: LogLevel = .info
    
    let logLevels = [
        ("debug", "Debug", "Verbose debugging"),
        ("info", "Info", "General information"),
        ("warning", "Warning", "Potential issues"),
        ("error", "Error", "Errors only"),
        ("fault", "Fault", "Critical failures only")
    ]
    
    var body: some View {
        NavigationStack {
            Form {
                // Master Debug Toggle
                Section {
                    Toggle("Debug Mode", isOn: Binding(
                        get: { showDebugLogs || showPerformanceOverlay || enableHotReload },
                        set: { enabled in
                            showDebugLogs = enabled
                            showPerformanceOverlay = enabled
                        }
                    ))
                    .font(JARVISFont.headline)
                    
                    Text("Enables all debugging features. Impacts performance and battery.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisAmber)
                } header: {
                    SectionHeader(title: "Debug Mode", subtitle: "Master debugging switch")
                }
                
                // Logging
                Section {
                    Toggle("Show Debug Logs", isOn: $showDebugLogs)
                    
                    if showDebugLogs {
                        Picker("Log Level", selection: $logLevel) {
                            ForEach(logLevels, id: \.0) { level in
                                VStack(alignment: .leading) {
                                    Text(level.1).font(JARVISFont.caption)
                                    Text(level.2).font(JARVISFont.caption2).foregroundColor(.secondary)
                                }.tag(level.0)
                            }
                        }
                        .pickerStyle(.menu)
                        
                        Toggle("Log to File", isOn: $logToFile)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Max Log Size (MB)")
                                Spacer()
                                Text("\(maxLogSize)")
                                    .font(JARVISFont.monospace)
                                    .foregroundColor(Color.jarvisTextSecondary)
                            }
                            Slider(value: Binding(
                                get: { Double(maxLogSize) },
                                set: { maxLogSize = Int($0) }
                            ), in: 1...100, step: 1)
                        }
                        .padding(.vertical, 4)
                        
                        Button("View Logs") {
                            isShowingLogs = true
                        }
                        .foregroundColor(Color.jarvisCyan)
                        
                        Button("Export Logs") {
                            // Export logs to file
                        }
                        .foregroundColor(Color.jarvisCyan)
                        
                        Button("Clear Logs") {
                            logs.removeAll()
                        }
                        .foregroundColor(Color.jarvisAmber)
                    }
                } header: {
                    SectionHeader(title: "Logging", subtitle: "Debug log configuration")
                }
                
                // Performance Overlay
                Section {
                    Toggle("Show Performance Overlay", isOn: $showPerformanceOverlay)
                    
                    if showPerformanceOverlay {
                        Toggle("Show FPS", isOn: $showFPS)
                        Toggle("Show GPU Memory", isOn: $showGPUMemory)
                        Toggle("Show CPU Usage", isOn: .constant(true)).disabled(true)
                        Toggle("Show Memory Usage", isOn: .constant(true)).disabled(true)
                        Toggle("Show Network Stats", isOn: .constant(true)).disabled(true)
                        Toggle("Show Battery Impact", isOn: .constant(true)).disabled(true)
                    }
                } header: {
                    SectionHeader(title: "Performance Overlay", subtitle: "Real-time metrics display")
                }
                
                // Hot Reload
                Section {
                    Toggle("Enable Hot Reload", isOn: $enableHotReload)
                    Text("Reload SwiftUI views on file changes (development only).")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Hot Reload", subtitle: "Development workflow")
                }
                
                // Visual Debugging
                Section {
                    Toggle("Show Touch Indicators", isOn: $showTouchIndicators)
                    Toggle("Slow Animations", isOn: $slowAnimations)
                    Toggle("Color Blended Layers", isOn: $colorBlendedLayers)
                    Toggle("Color Misaligned Images", isOn: $colorMisalignedImages)
                    
                    Text("Requires app restart. Uses UIKit debug options.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Visual Debugging", subtitle: "UI rendering diagnostics")
                }
                
                // Simulation
                Section {
                    Toggle("Show Memory Warnings", isOn: $showMemoryWarnings)
                    
                    Toggle("Simulate Memory Pressure", isOn: $simulateMemoryPressure)
                    Text("Trigger simulated memory warnings for testing.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Enable Metal Validation", isOn: $enableMetalValidation)
                    Text("Validate Metal API usage. Significant performance impact.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Show ANR Warnings", isOn: $showANRWarnings)
                    Text("Warn when main thread blocked > 100ms.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Simulation & Validation", subtitle: "Test edge cases")
                }
                
                // Inspectors
                Section {
                    NavigationLink("Debug Console") {
                        DebugConsoleView()
                    }
                    
                    NavigationLink("Performance Profiler") {
                        PerformanceProfilerView()
                    }
                    
                    NavigationLink("Network Inspector") {
                        NetworkInspectorView()
                    }
                    
                    NavigationLink("Memory Inspector") {
                        MemoryInspectorView()
                    }
                    
                    NavigationLink("View Hierarchy Inspector") {
                        ViewHierarchyInspectorView()
                    }
                    
                    NavigationLink("Metal Frame Capture") {
                        MetalFrameCaptureView()
                    }
                } header: {
                    SectionHeader(title: "Inspectors", subtitle: "Deep debugging tools")
                }
                
                // Feature Flags
                Section {
                    NavigationLink("Feature Flags") {
                        FeatureFlagsView()
                    }
                    
                    NavigationLink("A/B Testing") {
                        ABTestingView()
                    }
                    
                    NavigationLink("Crash Reporting Config") {
                        CrashReportingConfigView()
                    }
                    
                    NavigationLink("Analytics Config") {
                        AnalyticsConfigView()
                    }
                } header: {
                    SectionHeader(title: "Experimentation", subtitle: "Feature flags and testing")
                }
                
                // System Info
                Section {
                    SystemInfoRow(label: "iOS Version", value: UIDevice.current.systemVersion)
                    SystemInfoRow(label: "Device", value: UIDevice.current.model)
                    SystemInfoRow(label: "App Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")
                    SystemInfoRow(label: "Build", value: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown")
                    SystemInfoRow(label: "Swift Version", value: "6.0")
                    SystemInfoRow(label: "llama.cpp", value: "b13368")
                    SystemInfoRow(label: "Architecture", value: "arm64")
                    SystemInfoRow(label: "Thermal State", value: thermalStateDescription)
                } header: {
                    SectionHeader(title: "System Information", subtitle: "Device and build details")
                }
            }
            .navigationTitle("Debug & Developer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
            .sheet(isPresented: $isShowingLogs) {
                LogViewerView(logs: $logs)
            }
        }
    }
    
    private var thermalStateDescription: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }
}

// MARK: - Supporting Views

struct SystemInfoRow: View {
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .font(JARVISFont.monospace)
                .foregroundColor(Color.jarvisTextSecondary)
        }
    }
}

struct LogEntry: Identifiable {
    let id = UUID()
    let timestamp: Date
    let level: LogLevel
    let subsystem: String
    let message: String
    
    enum LogLevel: String, CaseIterable {
        case debug = "DEBUG"
        case info = "INFO"
        case warning = "WARNING"
        case error = "ERROR"
        case fault = "FAULT"
        
        var color: Color {
            switch self {
            case .debug: return .jarvisTextTertiary
            case .info: return .jarvisCyan
            case .warning: return .jarvisAmber
            case .error: return .jarvisOffline
            case .fault: return .red
            }
        }
    }
}

struct LogViewerView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var logs: [LogEntry]
    @State private var filterLevel: LogEntry.LogLevel? = nil
    @State private var searchText = ""
    
    var filteredLogs: [LogEntry] {
        logs.filter { log in
            (filterLevel == nil || log.level == filterLevel) &&
            (searchText.isEmpty || log.message.localizedCaseInsensitiveContains(searchText))
        }
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Filter bar
                HStack {
                    Picker("Level", selection: $filterLevel) {
                        Text("All").tag(nil as LogEntry.LogLevel?)
                        ForEach(LogEntry.LogLevel.allCases, id: \.self) { level in
                            Text(level.rawValue).tag(level as LogEntry.LogLevel?)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(width: 120)
                    
                    TextField("Filter...", text: $searchText)
                        .textFieldStyle(.roundedBorder)
                    
                    Button("Clear") { logs.removeAll() }
                        .foregroundColor(Color.jarvisAmber)
                }
                .padding()
                .background(Color.jarvisSurface)
                
                // Log list
                List(filteredLogs) { log in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(log.timestamp.formatted(date: .omitted, time: .standard))
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextTertiary)
                            Text(log.level.rawValue)
                                .font(JARVISFont.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(log.level.color.opacity(0.2))
                                .foregroundColor(log.level.color)
                                .clipShape(Capsule())
                            Text(log.subsystem)
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextSecondary)
                            Spacer()
                        }
                        Text(log.message)
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextPrimary)
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 2)
                }
            }
            .navigationTitle("Debug Logs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
        }
    }
}

struct PerformanceMetrics {
    var fps: Double = 60
    var cpuUsage: Double = 15
    var memoryUsage: Int64 = 256 * 1024 * 1024
    var gpuMemory: Int64 = 512 * 1024 * 1024
    var networkRx: Int64 = 0
    var networkTx: Int64 = 0
    var batteryLevel: Float = 1.0
    var thermalState: ProcessInfo.ThermalState = .nominal
}

struct PerformanceProfilerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var metrics = PerformanceMetrics()
    @State private var history: [(Date, Double)] = []
    @State private var timer: Timer?
    
    var body: some View {
        NavigationStack {
            List {
                Section("Real-time") {
                    MetricRow(label: "FPS", value: String(format: "%.1f", metrics.fps), unit: "fps", color: .jarvisCyan)
                    MetricRow(label: "CPU", value: String(format: "%.1f%%", metrics.cpuUsage), unit: "%", color: .jarvisTeal)
                    MetricRow(label: "Memory", value: ByteCountFormatter.string(fromByteCount: metrics.memoryUsage, countStyle: .memory), unit: "", color: .jarvisAmber)
                    MetricRow(label: "GPU Memory", value: ByteCountFormatter.string(fromByteCount: metrics.gpuMemory, countStyle: .memory), unit: "", color: .purple)
                    MetricRow(label: "Battery", value: String(format: "%.0f%%", metrics.batteryLevel * 100), unit: "%", color: .green)
                    MetricRow(label: "Thermal", value: thermalString(metrics.thermalState), unit: "", color: thermalColor(metrics.thermalState))
                }
                
                Section("Inference Metrics") {
                    MetricRow(label: "Tokens/sec", value: "42.3", unit: "tok/s", color: .jarvisCyan)
                    MetricRow(label: "Time to First Token", value: "234ms", unit: "ms", color: .jarvisTeal)
                    MetricRow(label: "Prefill Time", value: "1.2s", unit: "s", color: .jarvisAmber)
                    MetricRow(label: "Decode Time/token", value: "23.6ms", unit: "ms", color: .purple)
                    MetricRow(label: "KV Cache", value: "1.2 GB", unit: "", color: .green)
                }
            }
            .navigationTitle("Performance Profiler")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
            .onAppear { startTimer() }
            .onDisappear { timer?.invalidate() }
        }
    }
    
    private func startTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            metrics.fps = Double.random(in: 55...60)
            metrics.cpuUsage = Double.random(in: 10...30)
        }
    }
    
    private func thermalString(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }
    
    private func thermalColor(_ state: ProcessInfo.ThermalState) -> Color {
        switch state {
        case .nominal: return .jarvisOnline
        case .fair: return .jarvisAmber
        case .serious, .critical: return .jarvisOffline
        @unknown default: return .jarvisTextSecondary
        }
    }
}

struct MetricRow: View {
    let label: String
    let value: String
    let unit: String
    let color: Color
    
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .font(JARVISFont.monospace)
                .foregroundColor(color)
            if !unit.isEmpty {
                Text(unit)
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            }
        }
    }
}

struct NetworkInspectorView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var monitor = NetworkMonitor.shared
    
    var body: some View {
        List {
            Section("Active Connections") {
                ConnectionRow(name: "JARVIS MCP", endpoint: "wss://jarvis-ec2.taildddc83.ts.net:8444/mcp", status: .connected, rx: 1024*1024, tx: 512*1024)
                ConnectionRow(name: "REST API", endpoint: "https://jarvis-ec2.taildddc83.ts.net:8444", status: .connected, rx: 2*1024*1024, tx: 1*1024*1024)
                ConnectionRow(name: "Model Download", endpoint: "https://huggingface.co", status: .idle, rx: 0, tx: 0)
            }
            
            Section("DNS Cache") {
                DnsRow(domain: "jarvis-ec2.taildddc83.ts.net", ip: "100.117.67.113", ttl: 300)
                DnsRow(domain: "huggingface.co", ip: "172.67.1.2", ttl: 1800)
            }
        }
        .navigationTitle("Network Inspector")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

struct ConnectionRow: View {
    let name: String
    let endpoint: String
    let status: Status
    let rx: Int64
    let tx: Int64
    
    enum Status { case connected, connecting, idle, error }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name).font(JARVISFont.headline)
                Spacer()
                Circle().fill(statusColor).frame(width: 10, height: 10)
            }
            Text(endpoint).font(JARVISFont.caption2).foregroundColor(Color.jarvisTextTertiary)
            HStack {
                Label(ByteCountFormatter.string(fromByteCount: rx, countStyle: .file), systemImage: "arrow.down")
                Label(ByteCountFormatter.string(fromByteCount: tx, countStyle: .file), systemImage: "arrow.up")
            }
            .font(JARVISFont.caption2)
            .foregroundColor(Color.jarvisTextSecondary)
        }
        .padding(.vertical, 4)
    }
    
    var statusColor: Color {
        switch status {
        case .connected: return .jarvisOnline
        case .connecting: return .jarvisAmber
        case .idle: return .jarvisTextTertiary
        case .error: return .jarvisOffline
        }
    }
}

struct DnsRow: View {
    let domain: String
    let ip: String
    let ttl: Int
    
    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(domain).font(JARVISFont.caption)
                Text(ip).font(JARVISFont.monospace).foregroundColor(Color.jarvisTextSecondary)
            }
            Spacer()
            Text("TTL: \(ttl)s").font(JARVISFont.caption2).foregroundColor(Color.jarvisTextTertiary)
        }
    }
}

struct MemoryInspectorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var memoryInfo = MemoryInfo()
    
    var body: some View {
        List {
            Section("App Memory") {
                DebugMemoryRow(label: "Total Allocated", value: formatBytes(memoryInfo.totalAllocated))
                DebugMemoryRow(label: "Resident", value: formatBytes(memoryInfo.resident))
                DebugMemoryRow(label: "Virtual", value: formatBytes(memoryInfo.virtual))
                DebugMemoryRow(label: "Compressed", value: formatBytes(memoryInfo.compressed))
                DebugMemoryRow(label: "Swap", value: formatBytes(memoryInfo.swap))
            }
            
            Section("Categories") {
                DebugMemoryRow(label: "LLM Models", value: formatBytes(memoryInfo.models), color: .jarvisCyan)
                DebugMemoryRow(label: "KV Cache", value: formatBytes(memoryInfo.kvCache), color: .jarvisTeal)
                DebugMemoryRow(label: "Embeddings", value: formatBytes(memoryInfo.embeddings), color: .jarvisAmber)
                DebugMemoryRow(label: "UI & Framework", value: formatBytes(memoryInfo.ui), color: .purple)
                DebugMemoryRow(label: "Other", value: formatBytes(memoryInfo.other), color: .jarvisTextTertiary)
            }
            
            Section("Limits") {
                DebugMemoryRow(label: "Memory Limit", value: formatBytes(memoryInfo.limit), color: .jarvisOffline)
                DebugMemoryRow(label: "Available", value: formatBytes(memoryInfo.available), color: .jarvisOnline)
                DebugMemoryRow(label: "Pressure Level", value: memoryInfo.pressureLevel, color: pressureColor(memoryInfo.pressureLevel))
            }
        }
        .navigationTitle("Memory Inspector")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
    
    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .memory)
    }
    
    private func pressureColor(_ level: String) -> Color {
        switch level {
        case "Normal": return .jarvisOnline
        case "Warning": return .jarvisAmber
        case "Critical": return .jarvisOffline
        default: return .jarvisTextSecondary
        }
    }
}

struct MemoryInfo {
    var totalAllocated: Int64 = 2_147_483_648 // 2GB
    var resident: Int64 = 1_610_612_736
    var virtual: Int64 = 4_294_967_296
    var compressed: Int64 = 268_435_456
    var swap: Int64 = 0
    var models: Int64 = 1_073_741_824
    var kvCache: Int64 = 536_870_912
    var embeddings: Int64 = 134_217_728
    var ui: Int64 = 268_435_456
    var other: Int64 = 134_217_728
    var limit: Int64 = 6_442_450_944 // 6GB on 8GB device
    var available: Int64 = 4_294_967_296
    var pressureLevel: String = "Normal"
}

struct DebugMemoryRow: View {
    let label: String
    let value: String
    var color: Color = .jarvisTextSecondary
    
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .font(JARVISFont.monospace)
                .foregroundColor(color)
        }
    }
}

struct ViewHierarchyInspectorView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        Text("View Hierarchy Inspector")
            .navigationTitle("View Hierarchy")
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
    }
}

struct MetalFrameCaptureView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        Text("Metal Frame Capture")
            .navigationTitle("Metal Capture")
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
    }
}

struct FeatureFlagsView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        Text("Feature Flags")
            .navigationTitle("Feature Flags")
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
    }
}

struct ABTestingView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        Text("A/B Testing")
            .navigationTitle("A/B Testing")
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
    }
}

struct CrashReportingConfigView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        Text("Crash Reporting Config")
            .navigationTitle("Crash Reporting")
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
    }
}

struct AnalyticsConfigView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        Text("Analytics Config")
            .navigationTitle("Analytics")
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
    }
}

struct DebugConsoleView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var command = ""
    @State private var output = "JARVIS Debug Console\nType 'help' for commands\n>"
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    Text(output)
                        .font(JARVISFont.monospace)
                        .foregroundColor(Color.jarvisTextPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .background(Color.jarvisBackground)
                
                Divider()
                
                HStack {
                    Text(">").foregroundColor(Color.jarvisCyan)
                    TextField("Command", text: $command)
                        .textFieldStyle(.plain)
                        .font(JARVISFont.monospace)
                        .onSubmit { executeCommand() }
                    Button("Run") { executeCommand() }
                        .foregroundColor(Color.jarvisCyan)
                }
                .padding()
                .background(Color.jarvisSurface)
            }
            .navigationTitle("Debug Console")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        }
    }
    
    private func executeCommand() {
        output += "\n> \(command)\n"
        switch command.lowercased() {
        case "help":
            output += "Available: help, status, memory, models, clear, version\n"
        case "status":
            output += "JARVIS: Online | Model: Nemotron-3-Ultra | MCP: Connected\n"
        case "memory":
            output += "Allocated: 2.1GB | Resident: 1.6GB | Available: 4.3GB\n"
        case "models":
            output += "Loaded: Nemotron-3-Ultra-Q4_K_M (7B)\nCached: Llama-3.1-8B, Qwen2.5-7B\n"
        case "clear":
            output = ">"
        case "version":
            output += "JARVIS iOS 2.1.0 (build 3) | llama.cpp b13368 | Swift 6\n"
        default:
            output += "Unknown command. Type 'help'\n"
        }
        output += ">"
        command = ""
    }
}

#Preview {
    DebugSettingsView()
        .environmentObject(AppState.shared)
}