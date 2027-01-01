import SwiftUI

/// System Control View - Device and system management
struct SystemControlView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var controlCenterManager: ControlCenterManager
    @State private var showingRestartAlert = false

    var body: some View {
        NavigationStack {
            List {
                Section("Device") {
                    HStack {
                        Image(systemName: "iphone")
                            .foregroundColor(.cyan)
                        VStack(alignment: .leading) {
                            Text(UIDevice.current.name)
                                .font(.headline)
                            Text(UIDevice.current.model)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    HStack {
                        Image(systemName: "gear")
                            .foregroundColor(.teal)
                        VStack(alignment: .leading) {
                            Text("iOS \(UIDevice.current.systemVersion)")
                                .font(.headline)
                            Text("Build \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown")")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }

                Section("Battery & Power") {
                    BatteryRow()
                    ThermalRow()
                }

                Section("Memory") {
                    SystemMemoryRow()
                }

                Section("Network") {
                    NetworkRow()
                }

                Section("App") {
                    Button("Restart App") {
                        showingRestartAlert = true
                    }
                    .foregroundColor(.orange)

                    Button("Clear All Caches") {
                        // Clear caches
                    }
                    .foregroundColor(.orange)

                    Button("Reset Settings") {
                        // Reset settings
                    }
                    .foregroundColor(.red)
                }

                Section("Advanced") {
                    NavigationLink("Developer Settings") {
                        DeveloperSettingsView()
                    }
                    NavigationLink("Logs & Diagnostics") {
                        LogsView()
                    }
                }
            }
            .navigationTitle("System Control")
            .alert("Restart App?", isPresented: $showingRestartAlert) {
                Button("Cancel", role: .cancel) { }
                Button("Restart", role: .destructive) {
                    exit(0)
                }
            } message: {
                Text("This will terminate the app. You'll need to reopen it manually.")
            }
        }
    }
}

struct BatteryRow: View {
    var body: some View {
        let level = UIDevice.current.batteryLevel
        let state = UIDevice.current.batteryState

        HStack {
            Image(systemName: batteryIcon(for: level, state: state))
                .foregroundColor(batteryColor(for: level))
            VStack(alignment: .leading) {
                Text("Battery")
                    .font(.headline)
                Text("\(Int(level * 100))% · \(stateString(state))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            ProgressView(value: max(0, level))
                .frame(width: 100)
                .tint(batteryColor(for: level))
        }
    }

    private func batteryIcon(for level: Float, state: UIDevice.BatteryState) -> String {
        if state == .charging { return "battery.100.bolt" }
        if state == .full { return "battery.100" }
        if level >= 0.75 { return "battery.75" }
        if level >= 0.5 { return "battery.50" }
        if level >= 0.25 { return "battery.25" }
        return "battery.0"
    }

    private func batteryColor(for level: Float) -> Color {
        if level < 0.2 { return .red }
        if level < 0.5 { return .orange }
        return .green
    }

    private func stateString(_ state: UIDevice.BatteryState) -> String {
        switch state {
        case .charging: return "Charging"
        case .full: return "Full"
        case .unplugged: return "Discharging"
        default: return "Unknown"
        }
    }
}

struct ThermalRow: View {
    var body: some View {
        let thermalState = ProcessInfo.processInfo.thermalState

        HStack {
            Image(systemName: "thermometer")
                .foregroundColor(thermalColor(thermalState))
            VStack(alignment: .leading) {
                Text("Thermal State")
                    .font(.headline)
                Text(thermalString(thermalState))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Text(thermalString(thermalState))
                .font(.caption.weight(.medium))
                .foregroundColor(thermalColor(thermalState))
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
        case .nominal: return .green
        case .fair: return .yellow
        case .serious: return .orange
        case .critical: return .red
        @unknown default: return .gray
        }
    }
}

struct SystemMemoryRow: View {
    var body: some View {
        let total = ProcessInfo.processInfo.physicalMemory
        let available = ProcessInfo.processInfo.physicalMemoryAvailable
        let used = total - available
        let percent = Double(used) / Double(total) * 100

        HStack {
            Image(systemName: "memorychip")
                .foregroundColor(.cyan)
            VStack(alignment: .leading) {
                Text("Memory")
                    .font(.headline)
                Text("\(formatBytes(used)) / \(formatBytes(total))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text("\(String(format: "%.1f%%", percent))")
                    .font(.caption.weight(.medium))
                    .foregroundColor(percent > 90 ? .red : (percent > 70 ? .orange : .green))
                ProgressView(value: percent / 100)
                    .frame(width: 100)
            }
        }
    }

    private func formatBytes(_ bytes: UInt64) -> String {
        let gb = Double(bytes) / (1024 * 1024 * 1024)
        return String(format: "%.2f GB", gb)
    }
}

struct NetworkRow: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        HStack {
            Image(systemName: appState.mcpConnected ? "wifi" : "wifi.slash")
                .foregroundColor(appState.mcpConnected ? .green : .red)
            VStack(alignment: .leading) {
                Text("MCP Connection")
                    .font(.headline)
                Text(appState.mcpConnected ? "Connected" : "Disconnected")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            if appState.mcpConnected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
            }
        }
    }
}

struct DeveloperSettingsView: View {
    var body: some View {
        List {
            Section("Debug") {
                Toggle("Show Debug Info", isOn: .constant(false))
                Toggle("Verbose Logging", isOn: .constant(false))
                Toggle("Mock Network", isOn: .constant(false))
            }

            Section("Testing") {
                Button("Simulate Model Load") { }
                Button("Simulate Network Error") { }
                Button("Generate Test Data") { }
            }
        }
        .navigationTitle("Developer Settings")
    }
}

struct LogsView: View {
    @State private var logs: [String] = [
        "[INFO] App launched",
        "[INFO] Model loaded: Qwen 3.5 3B",
        "[INFO] MCP connected",
        "[DEBUG] Inference started",
        "[INFO] Inference completed: 42.3 tok/s"
    ]

    var body: some View {
        List(logs, id: \.self) { log in
            Text(log)
                .font(.system(.caption, design: .monospaced))
                .padding(.vertical, 2)
        }
        .navigationTitle("Logs")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Clear") {
                    logs.removeAll()
                }
            }
        }
    }
}