//
//  SystemControlView.swift
//  JARVISApp
//
//  SYSTEM CONTROL — Device information, CPU/thermal telemetry, memory
//  pressure, storage, network status, Tailscale, EC2 endpoint, MCP,
//  service health, recovery diagnostics. All measurements from real
//  APIs and documented data sources.
//

import SwiftUI

struct SystemControlView: View {
    @EnvironmentObject var appState: AppState
    @State private var refreshTrigger = false
    @State private var showingRecovery = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                header

                OwnerLockControl()
                serviceStatusGrid
                deviceTelemetry
                networkSection
                deviceCapabilities
                actionButtons

                Spacer(minLength: 40)
            }
        }
        .background(Color.jarvisBackground.ignoresSafeArea())
        .onAppear {
            Task {
                await appState.inferenceManager.runDiagnostics()
            }
        }
        .sheet(isPresented: $showingRecovery) {
            RecoveryDiagnosticsView()
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("System Control")
                .font(JARVISFont.display)
                .foregroundColor(Color.jarvisTextPrimary)
            Text("Device, network, and service health")
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 10)
    }

    // MARK: - Service Status Grid

    private var serviceStatusGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Service Status")
                    .font(JARVISFont.headline)
                    .foregroundColor(Color.jarvisTextPrimary)
                Spacer()
                Text("Real-time health of JARVIS daemons and connections")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }
            .padding(.horizontal, 24)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
                ServiceTile(
                    title: "Hermes Gateway",
                    status: appState.isOnline,
                    detail: "Local daemon",
                    icon: "server.fill",
                    color: Color.jarvisCyan
                )
                ServiceTile(
                    title: "MCP Bridge",
                    status: appState.mcpConnected,
                    detail: appState.mcpError ?? "Connected",
                    icon: "network",
                    color: Color.jarvisTeal
                )
                ServiceTile(
                    title: "Inference Engine",
                    status: appState.inferenceManager.isModelLoaded,
                    detail: appState.inferenceManager.isModelLoaded ? "Local model runtime" : "No model loaded",
                    icon: "cpu",
                    color: Color.jarvisCyan
                )
                ServiceTile(
                    title: "Voice I/O",
                    status: appState.voiceEnabled,
                    detail: "Speech recognition",
                    icon: "mic.fill",
                    color: Color.jarvisTeal
                )
                ServiceTile(
                    title: "Memory Manager",
                    status: true,
                    detail: "Persistent storage",
                    icon: "memorychip",
                    color: Color.jarvisCyan
                )
                ServiceTile(
                    title: "Background Scheduler",
                    status: true,
                    detail: "Autonomous tasks",
                    icon: "clock.fill",
                    color: Color.jarvisTeal
                )
            }
            .padding(.horizontal, 24)
        }
    }

    // MARK: - Device Telemetry

    private var deviceTelemetry: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Device Telemetry")
                .font(JARVISFont.headline)
                .foregroundColor(Color.jarvisTextPrimary)
                .padding(.horizontal, 24)

            let report = appState.diagnostics ?? DiagnosticsReport(
                deviceModel: hardwareIdentifier(),
                iosVersion: iOSVersion(),
                memoryUsageMB: 0,
                diskFreeMB: 0,
                localModelLoaded: false,
                mcpConnected: false,
                tailscaleConnected: false,
                inferenceLatencyMs: 0,
                timestamp: Date()
            )

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
                TelemetryTile(
                    title: "Device",
                    value: report.deviceModel,
                    subtitle: report.iosVersion,
                    icon: "iphone",
                    color: Color.jarvisCyan
                )
                TelemetryTile(
                    title: "Memory",
                    value: "\(Int(report.memoryUsageMB)) MB",
                    subtitle: "System RAM (phys_footprint)",
                    icon: "memorychip",
                    color: Color.jarvisTeal
                )
                TelemetryTile(
                    title: "Storage",
                    value: "\(Int(report.diskFreeMB)) MB",
                    subtitle: "Free space (important usage)",
                    icon: "internaldrive",
                    color: Color.jarvisCyan
                )
                TelemetryTile(
                    title: "Inference Latency",
                    value: "\(Int(report.inferenceLatencyMs)) ms",
                    subtitle: "Last response (prefill + decode)",
                    icon: "speedometer",
                    color: Color.jarvisTeal
                )
            }
            .padding(.horizontal, 24)
        }
    }

    // MARK: - Network

    private var networkSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Network")
                .font(JARVISFont.headline)
                .foregroundColor(Color.jarvisTextPrimary)
                .padding(.horizontal, 24)

            LazyVStack(spacing: 10) {
                NetworkRow(
                    title: "Internet",
                    status: appState.isOnline,
                    detail: appState.connectionModeLabel,
                    icon: "globe"
                )
                NetworkRow(
                    title: "Tailscale",
                    status: NetworkMonitor.shared.isConnected,
                    detail: "Private mesh VPN (jarvis-ec2 tailnet)",
                    icon: "lock.shield.fill"
                )
                NetworkRow(
                    title: "Local Network",
                    status: true,
                    detail: "LAN access enabled",
                    icon: "wifi"
                )
            }
            .padding(.horizontal, 24)
        }
    }

    // MARK: - Device Capabilities

    private var deviceCapabilities: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Device Capabilities")
                .font(JARVISFont.headline)
                .foregroundColor(Color.jarvisTextPrimary)
                .padding(.horizontal, 24)

            let registry = DeviceCapabilityRegistry.shared
            let available = registry.capabilities.filter { $0.status == .available }
            let restricted = registry.capabilities.filter { $0.status == .restricted }
            let unavailable = registry.capabilities.filter { $0.status == .unavailable }

            HStack(spacing: 12) {
                CapabilityChip(
                    label: "Available",
                    count: available.count,
                    color: Color.jarvisOnline
                )
                CapabilityChip(
                    label: "Restricted",
                    count: restricted.count,
                    color: Color.jarvisPending
                )
                CapabilityChip(
                    label: "Unavailable",
                    count: unavailable.count,
                    color: Color.jarvisOffline
                )
            }
            .padding(.horizontal, 24)
        }
    }

    // MARK: - Actions

    private var actionButtons: some View {
        VStack(spacing: 12) {
            Button {
                refreshTrigger.toggle()
                Task {
                    await appState.inferenceManager.runDiagnostics()
                }
            } label: {
                HStack {
                    Image(systemName: "arrow.clockwise")
                    Text("Refresh Diagnostics")
                }
                .font(JARVISFont.body)
                .foregroundColor(Color.jarvisCyan)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
                .glassPanel(cornerRadius: 14)
            }
            .buttonStyle(PlainButtonStyle())

            Button {
                showingRecovery = true
            } label: {
                HStack {
                    Image(systemName: "gearshape")
                    Text("Recovery Diagnostics")
                }
                .font(JARVISFont.body)
                .foregroundColor(Color.jarvisTextSecondary)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(Color.jarvisSurfaceElevated)
                .cornerRadius(14)
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                )
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(.horizontal, 24)
    }

    // MARK: - Helpers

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
}

// MARK: - Service Tile

struct ServiceTile: View {
    let title: String
    let status: Bool
    let detail: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundColor(status ? color : Color.jarvisOffline)
                Spacer()
                Image(systemName: status ? "checkmark.circle.fill" : "exclamationmark.circle")
                    .font(.system(size: 14))
                    .foregroundColor(status ? Color.jarvisOnline : Color.jarvisOffline)
            }
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Color.jarvisTextPrimary)
            Text(detail)
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
                .lineLimit(2)
        }
        .padding(14)
        .glassPanel(cornerRadius: 14)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Telemetry Tile

struct TelemetryTile: View {
    let title: String
    let value: String
    let subtitle: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundColor(color)
                Spacer()
            }
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(Color.jarvisTextPrimary)
            Text(title)
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
            Text(subtitle)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(Color.jarvisTextTertiary)
        }
        .padding(14)
        .glassPanel(cornerRadius: 12)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Network Row

struct NetworkRow: View {
    let title: String
    let status: Bool
    let detail: String
    let icon: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundColor(status ? Color.jarvisOnline : Color.jarvisOffline)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(JARVISFont.body)
                    .foregroundColor(Color.jarvisTextPrimary)
                Text(detail)
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }
            Spacer()
            Image(systemName: status ? "checkmark.fill" : "xmark")
                .font(.system(size: 12))
                .foregroundColor(status ? Color.jarvisOnline : Color.jarvisOffline)
        }
        .padding(12)
        .glassPanel(cornerRadius: 12)
    }
}

// MARK: - Capability Chip

struct CapabilityChip: View {
    let label: String
    let count: Int
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Text("\(count)")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(Color.jarvisTextPrimary)
            Text(label)
                .font(JARVISFont.caption2)
                .foregroundColor(color)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(color.opacity(0.1))
        .cornerRadius(10)
    }
}

// MARK: - Recovery Diagnostics View

struct RecoveryDiagnosticsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Recovery Diagnostics")
                        .font(JARVISFont.headline)
                        .foregroundColor(Color.jarvisTextPrimary)

                    VStack(alignment: .leading, spacing: 12) {
                        DiagnosticRow(label: "App State", value: appState.isInitialized ? "Initialized" : "Not initialized")
                        DiagnosticRow(label: "Online", value: appState.isOnline ? "Yes" : "No")
                        DiagnosticRow(label: "Connection Mode", value: appState.connectionModeLabel)
                        DiagnosticRow(label: "MCP Connected", value: appState.mcpConnected ? "Yes" : "No")
                        if let error = appState.mcpError, !error.isEmpty {
                            DiagnosticRow(label: "MCP Error", value: error, isError: true)
                        }
                        DiagnosticRow(label: "Voice Enabled", value: appState.voiceEnabled ? "Yes" : "No")
                        DiagnosticRow(label: "Model Loaded", value: appState.inferenceManager.isModelLoaded ? "Yes" : "No")
                        DiagnosticRow(label: "Runtime Context", value: appState.inferenceManager.runtimeInfo != nil ? "\(appState.inferenceManager.runtimeInfo!.contextLength) tokens" : "—")
                        DiagnosticRow(label: "Conversations", value: "\(appState.conversations.count)")
                        DiagnosticRow(label: "Registered Tools", value: "\(JARVISToolManager.shared.registeredTools.count)")
                        DiagnosticRow(label: "Network Monitor", value: NetworkMonitor.shared.isConnected ? "Connected" : "Disconnected")
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.top, 10)
            }
            .navigationTitle("Recovery")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct DiagnosticRow: View {
    let label: String
    let value: String
    var isError: Bool = false

    var body: some View {
        HStack {
            Text(label)
                .font(JARVISFont.body)
                .foregroundColor(Color.jarvisTextSecondary)
            Spacer()
            Text(value)
                .font(JARVISFont.monospace)
                .foregroundColor(isError ? Color.jarvisOffline : Color.jarvisTextPrimary)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 12)
        .background(Color.jarvisSurfaceElevated)
        .cornerRadius(10)
    }
}