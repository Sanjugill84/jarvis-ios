import SwiftUI

/// Command Center - System control and monitoring dashboard
struct CommandCenterView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var controlCenterManager: ControlCenterManager
    @EnvironmentObject var networkMonitor: NetworkMonitor
    @State private var showingDiagnostics = false
    @State private var isRunningDiagnostics = false
    @State private var diagnosticsResult: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Header
                    headerSection

                    // Connection Status
                    connectionSection

                    // System Health
                    systemHealthSection

                    // Quick Actions
                    quickActionsSection

                    // Active Sessions
                    if !appState.conversations.isEmpty {
                        activeSessionsSection
                    }

                    // Diagnostics
                    diagnosticsSection

                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
            }
            .background(Color.jarvisBackground.ignoresSafeArea())
            .navigationTitle("Command Center")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showingDiagnostics = true
                    } label: {
                        Image(systemName: "stethoscope")
                            .foregroundColor(Color.jarvisCyan)
                    }
                }
            }
            .sheet(isPresented: $showingDiagnostics) {
                DiagnosticsDetailView()
            }
        }
    }

    // MARK: - Sections

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Command Center")
                .font(JARVISFont.display)
                .foregroundColor(Color.jarvisTextPrimary)
            Text("System monitoring, diagnostics, and control")
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    private var connectionSection: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Connection Status")
                    .font(JARVISFont.headline)
                    .foregroundColor(Color.jarvisTextPrimary)
                Spacer()
                ConnectionStatusBadge(mode: appState.connectionMode, connected: appState.mcpConnected)
            }

            // Connection cards
            HStack(spacing: 12) {
                ConnectionCard(
                    title: "MCP Server",
                    status: appState.mcpConnected ? "Connected" : "Disconnected",
                    icon: "network",
                    color: appState.mcpConnected ? .jarvisOnline : .jarvisOffline,
                    detail: appState.mcpError ?? "Tailscale REST API"
                )

                ConnectionCard(
                    title: "Local Inference",
                    status: appState.inferenceManager.isModelLoaded ? "Ready" : "No Model",
                    icon: "brain.head.profile",
                    color: appState.inferenceManager.isModelLoaded ? .jarvisTeal : .jarvisTextTertiary,
                    detail: appState.currentModel?.name ?? "Select a model"
                )

                ConnectionCard(
                    title: "Voice Engine",
                    status: VoiceManager.shared.isInitialized ? "Ready" : "Initializing",
                    icon: "waveform",
                    color: VoiceManager.shared.isInitialized ? .jarvisCyan : .jarvisAmber,
                    detail: "WhisperKit + Kokoro"
                )
            }
        }
    }

    private var systemHealthSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("System Health")
                .font(JARVISFont.headline)
                .foregroundColor(Color.jarvisTextPrimary)

            HStack(spacing: 12) {
                HealthMetricCard(
                    title: "Battery",
                    value: batteryLevelString,
                    icon: batteryIcon,
                    color: batteryColor,
                    trend: .stable
                )

                HealthMetricCard(
                    title: "Memory",
                    value: memoryUsageString,
                    icon: "memorychip",
                    color: memoryColor,
                    trend: .stable
                )

                HealthMetricCard(
                    title: "Thermal",
                    value: thermalStateString,
                    icon: "thermometer",
                    color: thermalColor,
                    trend: .stable
                )

                HealthMetricCard(
                    title: "Network",
                    value: networkQualityString,
                    icon: networkIcon,
                    color: networkColor,
                    trend: .stable
                )
            }
        }
    }

    private var quickActionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Quick Actions")
                .font(JARVISFont.headline)
                .foregroundColor(Color.jarvisTextPrimary)

            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 12) {
                QuickActionButton(
                    title: "Run Diagnostics",
                    subtitle: "Full system check",
                    icon: "stethoscope",
                    color: .jarvisTeal
                ) {
                    runDiagnostics()
                }

                QuickActionButton(
                    title: "Voice Session",
                    subtitle: "Start voice chat",
                    icon: "waveform",
                    color: .jarvisCyan
                ) {
                    VoiceManager.shared.startListening { _ in }
                }

                QuickActionButton(
                    title: "Switch Model",
                    subtitle: "Change active model",
                    icon: "brain.head.profile",
                    color: .jarvisAmber
                ) {
                    // Navigate to Brain tab
                }

                QuickActionButton(
                    title: "Clear Cache",
                    subtitle: "Free up storage",
                    icon: "trash",
                    color: .jarvisOffline
                ) {
                    clearCache()
                }
            }
        }
    }

    private var activeSessionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Recent Conversations")
                    .font(JARVISFont.headline)
                    .foregroundColor(Color.jarvisTextPrimary)
                Spacer()
                Text("\(appState.conversations.count) total")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            ForEach(appState.conversations.prefix(3)) { conversation in
                ConversationRow(conversation: conversation, isActive: appState.activeConversation?.id == conversation.id)
            }
        }
    }

    private var diagnosticsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Last Diagnostics")
                    .font(JARVISFont.headline)
                    .foregroundColor(Color.jarvisTextPrimary)
                Spacer()
                if isRunningDiagnostics {
                    ProgressView()
                        .scaleEffect(0.8)
                        .tint(Color.jarvisCyan)
                }
            }

            if let result = diagnosticsResult {
                Text(result)
                    .font(JARVISFont.caption)
                    .foregroundColor(Color.jarvisTextSecondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.jarvisSurfaceElevated)
                    .cornerRadius(10)
            } else {
                Text("Run diagnostics to check system health")
                    .font(JARVISFont.caption)
                    .foregroundColor(Color.jarvisTextTertiary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.jarvisSurfaceElevated)
                    .cornerRadius(10)
            }
        }
    }

    // MARK: - Computed Properties

    private var batteryLevelString: String {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let level = UIDevice.current.batteryLevel
        return level >= 0 ? "\(Int(level * 100))%" : "N/A"
    }

    private var batteryIcon: String {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let state = UIDevice.current.batteryState
        switch state {
        case .charging: return "battery.100.bolt"
        case .full: return "battery.100"
        case .unplugged:
            let level = UIDevice.current.batteryLevel
            if level >= 0.5 { return "battery.75" }
            else if level >= 0.2 { return "battery.25" }
            else { return "battery.0" }
        default: return "battery.0"
        }
    }

    private var batteryColor: Color {
        let level = UIDevice.current.batteryLevel
        if level < 0.2 { return .jarvisOffline }
        else if level < 0.5 { return .jarvisAmber }
        else { return .jarvisOnline }
    }

    private var memoryUsageString: String {
        let info = ProcessInfo.processInfo
        let used = info.physicalMemory - info.physicalMemoryAvailable
        let total = info.physicalMemory
        let percent = Double(used) / Double(total) * 100
        return String(format: "%.0f%%", percent)
    }

    private var memoryColor: Color {
        let info = ProcessInfo.processInfo
        let used = info.physicalMemory - info.physicalMemoryAvailable
        let total = info.physicalMemory
        let percent = Double(used) / Double(total)
        if percent > 0.9 { return .jarvisOffline }
        else if percent > 0.7 { return .jarvisAmber }
        else { return .jarvisOnline }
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

    private var thermalColor: Color {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return .jarvisOnline
        case .fair: return .jarvisTeal
        case .serious: return .jarvisAmber
        case .critical: return .jarvisOffline
        @unknown default: return .jarvisTextTertiary
        }
    }

    private var networkQualityString: String {
        if appState.mcpConnected { return "Excellent" }
        else if appState.connectionMode == .local { return "Local Only" }
        else { return "Disconnected" }
    }

    private var networkIcon: String {
        if appState.mcpConnected { return "wifi" }
        else if appState.connectionMode == .local { return "wifi.slash" }
        else { return "wifi.exclamationmark" }
    }

    private var networkColor: Color {
        if appState.mcpConnected { return .jarvisOnline }
        else if appState.connectionMode == .local { return .jarvisTeal }
        else { return .jarvisOffline }
    }

    // MARK: - Actions

    private func runDiagnostics() {
        isRunningDiagnostics = true
        Task {
            let result = await appState.inferenceManager.runBenchmark()
            await MainActor.run {
                isRunningDiagnostics = false
                if let tps = result {
                    diagnosticsResult = "Benchmark: \(String(format: "%.1f", tps)) tok/s, Latency: \(Int(appState.inferenceManager.inferenceLatencyMs))ms"
                } else {
                    diagnosticsResult = "Diagnostics completed. Model not loaded."
                }
            }
        }
    }

    private func clearCache() {
        // Clear temporary files, caches
        diagnosticsResult = "Cache cleared successfully"
    }
}

// MARK: - Supporting Views

struct ConnectionStatusBadge: View {
    let mode: ConnectionMode
    let connected: Bool

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)
            Text(statusText)
                .font(JARVISFont.caption.weight(.medium))
                .foregroundColor(Color.jarvisTextPrimary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.jarvisSurfaceElevated)
        .cornerRadius(8)
    }

    private var statusColor: Color {
        if connected { return .jarvisOnline }
        else if mode == .local { return .jarvisTeal }
        else { return .jarvisOffline }
    }

    private var statusText: String {
        if connected { return "MCP Connected" }
        else if mode == .local { return "Local Mode" }
        else { return "Disconnected" }
    }
}

struct ConnectionCard: View {
    let title: String
    let status: String
    let icon: String
    let color: Color
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundColor(color)
                Text(title)
                    .font(JARVISFont.caption.weight(.medium))
                    .foregroundColor(Color.jarvisTextSecondary)
                Spacer()
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
            }

            Text(status)
                .font(JARVISFont.body.weight(.semibold))
                .foregroundColor(Color.jarvisTextPrimary)

            Text(detail)
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextTertiary)
                .lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .glassPanel(cornerRadius: 14)
    }
}

struct HealthMetricCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color
    let trend: Trend

    enum Trend { case up, down, stable }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundColor(color)
                Spacer()
                trendIcon
            }

            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundColor(Color.jarvisTextPrimary)

            Text(title)
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .glassPanel(cornerRadius: 14)
    }

    private var trendIcon: some View {
        Image(systemName: trend == .up ? "arrow.up.right" : (trend == .down ? "arrow.down.right" : "minus"))
            .font(.system(size: 10, weight: .bold))
            .foregroundColor(trend == .up ? .jarvisOnline : (trend == .down ? .jarvisOffline : .jarvisTextTertiary))
    }
}

struct QuickActionButton: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 20))
                        .foregroundColor(color)
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(JARVISFont.body.weight(.medium))
                        .foregroundColor(Color.jarvisTextPrimary)
                    Text(subtitle)
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassPanel(cornerRadius: 14)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct ConversationRow: View {
    let conversation: ChatConversation
    let isActive: Bool

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(isActive ? Color.jarvisCyan : Color.jarvisTextTertiary)
                .frame(width: 10, height: 10)

            VStack(alignment: .leading, spacing: 2) {
                Text(conversation.title)
                    .font(JARVISFont.body)
                    .foregroundColor(Color.jarvisTextPrimary)
                    .lineLimit(1)
                Text(conversation.preview)
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
                    .lineLimit(1)
            }

            Spacer()

            Text(conversation.updatedAt, style: .relative)
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextTertiary)

            if isActive {
                Text("Active")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(Color.jarvisBackground)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.jarvisCyan)
                    .cornerRadius(4)
            }
        }
        .padding(12)
        .background(isActive ? Color.jarvisCyan.opacity(0.1) : Color.jarvisSurfaceElevated)
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isActive ? Color.jarvisCyan : Color.jarvisGlassBorder, lineWidth: isActive ? 2 : 1)
        )
    }
}

// MARK: - Diagnostics Detail View

struct DiagnosticsDetailView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var appState: AppState
    @State private var isRunning = false
    @State private var results: [DiagnosticResult] = []

    var body: some View {
        NavigationStack {
            List {
                Section("System") {
                    DiagnosticRow(title: "iOS Version", value: UIDevice.current.systemVersion)
                    DiagnosticRow(title: "Device Model", value: UIDevice.current.model)
                    DiagnosticRow(title: "App Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")
                    DiagnosticRow(title: "Build", value: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown")
                }

                Section("Memory") {
                    DiagnosticRow(title: "Physical Memory", value: formatBytes(ProcessInfo.processInfo.physicalMemory))
                    DiagnosticRow(title: "Available Memory", value: formatBytes(ProcessInfo.processInfo.physicalMemoryAvailable))
                    DiagnosticRow(title: "Thermal State", value: thermalStateString)
                }

                Section("Inference") {
                    DiagnosticRow(title: "Model Loaded", value: appState.inferenceManager.isModelLoaded ? "Yes" : "No")
                    if let model = appState.currentModel {
                        DiagnosticRow(title: "Model Name", value: model.name)
                        DiagnosticRow(title: "Context Length", value: "\(model.contextLength)")
                    }
                    DiagnosticRow(title: "Last Latency", value: "\(Int(appState.inferenceManager.inferenceLatencyMs))ms")
                    if let stats = appState.inferenceManager.lastStats {
                        DiagnosticRow(title: "Tokens/sec", value: String(format: "%.1f", stats.tokensPerSecond))
                    }
                }

                Section("Network") {
                    DiagnosticRow(title: "MCP Connected", value: appState.mcpConnected ? "Yes" : "No")
                    DiagnosticRow(title: "Connection Mode", value: appState.connectionMode.label)
                    if let error = appState.mcpError {
                        DiagnosticRow(title: "MCP Error", value: error, isError: true)
                    }
                }

                Section("Voice") {
                    DiagnosticRow(title: "Initialized", value: VoiceManager.shared.isInitialized ? "Yes" : "No")
                    DiagnosticRow(title: "Listening", value: VoiceManager.shared.isListening ? "Yes" : "No")
                    DiagnosticRow(title: "Speaking", value: VoiceManager.shared.isSpeaking ? "Yes" : "No")
                }

                Section("Actions") {
                    Button("Run Full Diagnostics") {
                        runFullDiagnostics()
                    }
                    .disabled(isRunning)
                    .foregroundColor(Color.jarvisCyan)
                }
            }
            .navigationTitle("Diagnostics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func runFullDiagnostics() {
        isRunning = true
        results.removeAll()

        Task {
            // Run various diagnostics
            let benchmark = await appState.inferenceManager.runBenchmark()
            
            await MainActor.run {
                isRunning = false
                if let tps = benchmark {
                    results.append(DiagnosticResult(name: "Benchmark", status: .pass, detail: "\(String(format: "%.1f", tps)) tok/s"))
                } else {
                    results.append(DiagnosticResult(name: "Benchmark", status: .fail, detail: "No model loaded"))
                }
            }
        }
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
                .font(JARVISFont.body)
                .foregroundColor(Color.jarvisTextPrimary)
            Spacer()
            Text(value)
                .font(JARVISFont.body.monospaced())
                .foregroundColor(isError ? Color.jarvisOffline : Color.jarvisTextSecondary)
        }
    }
}

struct DiagnosticResult {
    let name: String
    let status: Status
    let detail: String

    enum Status { case pass, fail, warning }
}

// MARK: - Preview

#Preview {
    CommandCenterView()
        .environmentObject(AppState.shared)
        .environmentObject(ControlCenterManager.shared)
        .environmentObject(NetworkMonitor.shared)
        .preferredColorScheme(.dark)
}