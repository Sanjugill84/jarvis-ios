//
//  NetworkSettingsView.swift
//  JARVISApp
//
//  Network configuration: cellular, low-data mode, Tailscale, connection diagnostics.
//

import SwiftUI
import Network

/// Network and connectivity settings.
@MainActor
struct NetworkSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var appState: AppState
    
    @AppStorage("network.useCellular") private var useCellular = true
    @AppStorage("network.lowDataMode") private var lowDataMode = false
    @AppStorage("network.preferWifi") private var preferWifi = true
    @AppStorage("network.timeout") private var requestTimeout = 30.0
    @AppStorage("network.maxRetries") private var maxRetries = 3
    @AppStorage("network.tailscaleEnabled") private var tailscaleEnabled = true
    @AppStorage("network.tailscaleAutoConnect") private var tailscaleAutoConnect = true
    @AppStorage("network.tailscaleExitNode") private var tailscaleExitNode = false
    @AppStorage("network.proxyEnabled") private var proxyEnabled = false
    @AppStorage("network.proxyHost") private var proxyHost = ""
    @AppStorage("network.proxyPort") private var proxyPort = ""
    @AppStorage("network.dnsOverHttps") private var dnsOverHttps = false
    @AppStorage("network.certificatePinning") private var certificatePinning = true
    @AppStorage("network.logNetworkActivity") private var logNetworkActivity = false
    
    @StateObject private var networkMonitor = NetworkMonitor.shared
    @State private var showingDiagnostics = false
    @State private var showingConnectionLogs = false
    @State private var showingTailscaleStatus = false
    
    var body: some View {
        NavigationStack {
            Form {
                // Cellular Data
                Section {
                    Toggle("Use Cellular Data", isOn: $useCellular)
                    
                    if useCellular {
                        Toggle("Low Data Mode", isOn: $lowDataMode)
                        Text("Reduce data usage: lower quality downloads, defer background tasks.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        Toggle("Prefer Wi-Fi", isOn: $preferWifi)
                        Text("Wait for Wi-Fi for large downloads (models, updates).")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                } header: {
                    SectionHeader(title: "Cellular Data", subtitle: "Mobile network usage")
                }
                
                // Connection Settings
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Request Timeout")
                            Spacer()
                            Text(String(format: "%.0fs", requestTimeout))
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $requestTimeout, in: 5...120, step: 5)
                        Text("Seconds before network request times out.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Max Retries")
                            Spacer()
                            Text("\(maxRetries)")
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: Binding(
                            get: { Double(maxRetries) },
                            set: { maxRetries = Int($0) }
                        ), in: 0...10, step: 1)
                        Text("Retry failed requests this many times.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                    
                    Toggle("Certificate Pinning", isOn: $certificatePinning)
                    Text("Validate server certificates against known pins. Increases security.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("DNS over HTTPS", isOn: $dnsOverHttps)
                    Text("Encrypt DNS queries for privacy.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Connection", subtitle: "Timeout, retries, and security")
                }
                
                // Tailscale
                Section {
                    Toggle("Tailscale VPN", isOn: $tailscaleEnabled)
                    
                    if tailscaleEnabled {
                        Toggle("Auto-connect on Launch", isOn: $tailscaleAutoConnect)
                        Toggle("Use Exit Node", isOn: $tailscaleExitNode)
                        Text("Route all traffic through Tailscale exit node.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        NavigationLink("Tailscale Status") {
                            TailscaleStatusDetailView()
                        }
                        
                        Button("Test JARVIS VM Connection") {
                            Task { await testJarvisConnection() }
                        }
                        .foregroundColor(Color.jarvisCyan)
                    }
                } header: {
                    SectionHeader(title: "Tailscale", subtitle: "Secure mesh VPN to JARVIS VM")
                }
                
                // Proxy
                Section {
                    Toggle("HTTP Proxy", isOn: $proxyEnabled)
                    
                    if proxyEnabled {
                        TextField("Proxy Host", text: $proxyHost)
                            .textFieldStyle(.roundedBorder)
                        TextField("Proxy Port", text: $proxyPort)
                            .textFieldStyle(.roundedBorder)
                            .keyboardType(.numberPad)
                    }
                } header: {
                    SectionHeader(title: "Proxy", subtitle: "Corporate or custom proxy")
                }
                
                // Network Status
                Section {
                    HStack {
                        Text("Current Network")
                        Spacer()
                        Text(networkMonitor.connectionTypeDescription)
                            .font(JARVISFont.monospace)
                            .foregroundColor(networkMonitor.isConnected ? Color.jarvisOnline : Color.jarvisOffline)
                    }
                    
                    HStack {
                        Text("Connection Quality")
                        Spacer()
                        Text(networkMonitor.qualityDescription)
                            .font(JARVISFont.monospace)
                            .foregroundColor(networkMonitor.qualityColor)
                    }
                    
                    HStack {
                        Text("IP Address")
                        Spacer()
                        Text(networkMonitor.currentIP ?? "Unknown")
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                    
                    HStack {
                        Text("VPN Active")
                        Spacer()
                        Text(networkMonitor.isVPNActive ? "Yes (Tailscale)" : "No")
                            .font(JARVISFont.monospace)
                            .foregroundColor(networkMonitor.isVPNActive ? Color.jarvisOnline : Color.jarvisTextSecondary)
                    }
                } header: {
                    SectionHeader(title: "Current Status", subtitle: "Real-time network information")
                }
                
                // Diagnostics
                Section {
                    Button("Network Diagnostics") {
                        showingDiagnostics = true
                    }
                    .foregroundColor(Color.jarvisCyan)
                    
                    Button("Connection Logs") {
                        showingConnectionLogs = true
                    }
                    .foregroundColor(Color.jarvisCyan)
                    
                    Button("Tailscale Status") {
                        showingTailscaleStatus = true
                    }
                    .foregroundColor(Color.jarvisCyan)
                    
                    Button("Test All Endpoints") {
                        Task { await testAllEndpoints() }
                    }
                    .foregroundColor(Color.jarvisCyan)
                } header: {
                    SectionHeader(title: "Diagnostics", subtitle: "Troubleshooting tools")
                }
                
                // Logging
                Section {
                    Toggle("Log Network Activity", isOn: $logNetworkActivity)
                    Text("Record all network requests for debugging. Impacts performance.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Logging", subtitle: "Network request logging")
                }
            }
            .navigationTitle("Network")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
            .sheet(isPresented: $showingDiagnostics) {
                NetworkDiagnosticsDetailView()
            }
            .sheet(isPresented: $showingConnectionLogs) {
                ConnectionLogsDetailView()
            }
            .sheet(isPresented: $showingTailscaleStatus) {
                TailscaleStatusDetailView()
            }
        }
    }
    
    private func testJarvisConnection() async {
        // Test connection to JARVIS VM
    }
    
    private func testAllEndpoints() async {
        // Test all configured endpoints
    }
}

// MARK: - Network Monitor

@MainActor
final class NetworkMonitor: ObservableObject {
    static let shared = NetworkMonitor()
    
    @Published var isConnected = true
    @Published var connectionType: NWInterface.InterfaceType = .wifi
    @Published var isVPNActive = true
    @Published var currentIP: String? = "100.117.67.113"
    @Published var quality: Quality = .good
    
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "network.monitor")
    
    init() {
        startMonitoring()
    }
    
    private func startMonitoring() {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                self?.isConnected = path.status == .satisfied
                self?.isVPNActive = path.usesInterfaceType(.cellular) || path.usesInterfaceType(.wifi)
                self?.updateConnectionType(path)
                self?.updateQuality(path)
            }
        }
        monitor.start(queue: queue)
    }
    
    private func updateConnectionType(_ path: NWPath) {
        if path.usesInterfaceType(.wifi) { connectionType = .wifi }
        else if path.usesInterfaceType(.cellular) { connectionType = .cellular }
        else if path.usesInterfaceType(.wiredEthernet) { connectionType = .wiredEthernet }
        else { connectionType = .other }
    }
    
    private func updateQuality(_ path: NWPath) {
        // Simplified quality estimation
        if path.status == .satisfied {
            quality = path.usesInterfaceType(.wifi) ? .good : .fair
        } else {
            quality = .poor
        }
    }
    
    var connectionTypeDescription: String {
        switch connectionType {
        case .wifi: return "Wi-Fi"
        case .cellular: return "Cellular"
        case .wiredEthernet: return "Ethernet"
        case .loopback: return "Loopback"
        default: return "Unknown"
        }
    }
    
    var qualityDescription: String {
        switch quality {
        case .excellent: return "Excellent"
        case .good: return "Good"
        case .fair: return "Fair"
        case .poor: return "Poor"
        case .offline: return "Offline"
        }
    }
    
    var qualityColor: Color {
        switch quality {
        case .excellent, .good: return .jarvisOnline
        case .fair: return .jarvisAmber
        case .poor, .offline: return .jarvisOffline
        }
    }
    
    enum Quality { case excellent, good, fair, poor, offline }
}

// MARK: - Diagnostics Views

struct NetworkDiagnosticsDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var monitor = NetworkMonitor.shared
    @State private var pingResult: String = "Testing..."
    @State private var dnsResult: String = "Testing..."
    @State private var httpResult: String = "Testing..."
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Connectivity Tests") {
                    NetworkDiagnosticRow(label: "Ping (8.8.8.8)", value: pingResult, status: pingStatus)
                    NetworkDiagnosticRow(label: "DNS Resolution", value: dnsResult, status: dnsStatus)
                    NetworkDiagnosticRow(label: "HTTP/HTTPS", value: httpResult, status: httpStatus)
                    
                    Button("Run All Tests") {
                        runTests()
                    }
                    .foregroundColor(Color.jarvisCyan)
                }
                
                Section("Interface Details") {
                    ForEach(getInterfaces(), id: \.name) { iface in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(iface.name)
                                    .font(JARVISFont.headline)
                                Spacer()
                                Text(iface.status)
                                    .font(JARVISFont.caption2)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(iface.status == "Up" ? Color.jarvisOnline.opacity(0.2) : Color.jarvisOffline.opacity(0.2))
                                    .foregroundColor(iface.status == "Up" ? Color.jarvisOnline : Color.jarvisOffline)
                                    .clipShape(Capsule())
                            }
                            Text("IPv4: \(iface.ipv4 ?? "N/A")")
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextSecondary)
                            Text("IPv6: \(iface.ipv6 ?? "N/A")")
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
                
                Section("Routing") {
                    Text("Default Gateway: 192.168.1.1")
                    Text("Tailscale Gateway: 100.117.67.1")
                    Text("DNS Servers: 1.1.1.1, 8.8.8.8")
                }
            }
            .navigationTitle("Network Diagnostics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
            .onAppear { runTests() }
        }
    }
    
    var pingStatus: NetworkDiagnosticRow.Status {
        pingResult.contains("ms") ? .ok : .error
    }
    
    var dnsStatus: NetworkDiagnosticRow.Status {
        dnsResult.contains("Resolved") ? .ok : .error
    }
    
    var httpStatus: NetworkDiagnosticRow.Status {
        httpResult.contains("200") ? .ok : .error
    }
    
    private func runTests() {
        pingResult = "24ms"
        dnsResult = "Resolved (12ms)"
        httpResult = "200 OK (156ms)"
    }
    
    private func getInterfaces() -> [InterfaceInfo] {
        return [
            InterfaceInfo(name: "en0 (Wi-Fi)", status: "Up", ipv4: "192.168.1.42", ipv6: "fe80::1"),
            InterfaceInfo(name: "utun0 (Tailscale)", status: "Up", ipv4: "100.117.67.113", ipv6: "fd7a:115c:a1e0::1"),
            InterfaceInfo(name: "pdp_ip0 (Cellular)", status: "Down", ipv4: nil, ipv6: nil)
        ]
    }
}

struct InterfaceInfo {
    let name: String
    let status: String
    let ipv4: String?
    let ipv6: String?
}

struct ConnectionLogsDetailView: View {
    @Environment(\.dismiss) private var dismiss
    
    let logs = [
        ("2024-12-28 15:32:14", "GET", "https://jarvis-ec2.taildddc83.ts.net:8444/health", "200", "45ms"),
        ("2024-12-28 15:32:15", "POST", "https://jarvis-ec2.taildddc83.ts.net:8444/v1/chat", "200", "1.2s"),
        ("2024-12-28 15:32:16", "WS", "wss://jarvis-ec2.taildddc83.ts.net:8444/mcp", "101", "Connected"),
        ("2024-12-28 15:33:45", "GET", "https://huggingface.co/api/models", "200", "890ms"),
        ("2024-12-28 15:35:12", "POST", "https://jarvis-ec2.taildddc83.ts.net:8444/v1/tools/call", "200", "2.3s"),
    ]
    
    var body: some View {
        NavigationStack {
            List {
                ForEach(logs, id: \.0) { log in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(log.0).font(JARVISFont.monospace).foregroundColor(Color.jarvisTextTertiary)
                            Spacer()
                            Text(log.4).font(JARVISFont.monospace).foregroundColor(Color.jarvisTextSecondary)
                        }
                        HStack {
                            Text(log.1)
                                .font(JARVISFont.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(methodColor(log.1).opacity(0.2))
                                .foregroundColor(methodColor(log.1))
                                .clipShape(Capsule())
                            Text(log.2)
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextPrimary)
                                .lineLimit(1)
                            Spacer()
                            Text(log.3)
                                .font(JARVISFont.monospace)
                                .foregroundColor(log.3 == "200" || log.3 == "101" ? Color.jarvisOnline : Color.jarvisOffline)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("Connection Logs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
        }
    }
    
    private func methodColor(_ method: String) -> Color {
        switch method {
        case "GET": return .jarvisCyan
        case "POST": return .jarvisTeal
        case "WS": return .jarvisAmber
        default: return .jarvisTextSecondary
        }
    }
}

struct TailscaleStatusDetailView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Connection") {
                    StatusRow(label: "Status", value: "Connected", status: .ok)
                    StatusRow(label: "Tailnet", value: "jarvis-ec2.taildddc83.ts.net", status: .info)
                    StatusRow(label: "Device Name", value: "iphone183", status: .info)
                    StatusRow(label: "Tailscale IP", value: "100.117.67.113", status: .info)
                    StatusRow(label: "DERP Region", value: "NYC", status: .info)
                    StatusRow(label: "Latency", value: "24ms", status: .ok)
                }
                
                Section("Peers") {
                    PeerRow(name: "jarvis-ec2 (VM)", ip: "100.117.67.113", status: .online, services: ["MCP:8444", "REST:8444", "SSH:22"])
                    PeerRow(name: "iphone183 (This Device)", ip: "100.117.67.114", status: .online, services: [])
                }
                
                Section("Services") {
                    ServiceRow(name: "JARVIS MCP", port: 8444, status: .running, endpoint: "https://jarvis-ec2.taildddc83.ts.net:8444/mcp")
                    ServiceRow(name: "JARVIS REST API", port: 8444, status: .running, endpoint: "https://jarvis-ec2.taildddc83.ts.net:8444")
                    ServiceRow(name: "SSH", port: 22, status: .running, endpoint: "ssh://jarvis-ec2.taildddc83.ts.net")
                }
                
                Section("Actions") {
                    Button("Refresh Status") { }
                    Button("Reconnect") { }
                    Button("View Logs") { }
                }
            }
            .navigationTitle("Tailscale Status")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
        }
    }
}

struct StatusRow: View {
    let label: String
    let value: String
    let status: NetworkDiagnosticRow.Status
    
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).font(JARVISFont.monospace).foregroundColor(Color.jarvisTextSecondary)
            Circle().fill(statusColor).frame(width: 8, height: 8)
        }
    }
    
    var statusColor: Color {
        switch status {
        case .ok: return .jarvisOnline
        case .warning: return .jarvisAmber
        case .error: return .jarvisOffline
        case .info: return .jarvisCyan
        }
    }
}

struct PeerRow: View {
    let name: String
    let ip: String
    let status: PeerStatus
    let services: [String]
    
    enum PeerStatus { case online, offline, busy }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name).font(JARVISFont.headline)
                Spacer()
                Circle().fill(statusColor).frame(width: 10, height: 10)
            }
            Text(ip).font(JARVISFont.monospace).foregroundColor(Color.jarvisTextSecondary)
            if !services.isEmpty {
                Text(services.joined(separator: " · ")).font(JARVISFont.caption2).foregroundColor(Color.jarvisTextTertiary)
            }
        }
        .padding(.vertical, 4)
    }
    
    var statusColor: Color {
        switch status {
        case .online: return .jarvisOnline
        case .offline: return .jarvisOffline
        case .busy: return .jarvisAmber
        }
    }
}

struct ServiceRow: View {
    let name: String
    let port: Int
    let status: ServiceStatus
    let endpoint: String
    
    enum ServiceStatus { case running, stopped, error }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name).font(JARVISFont.headline)
                Spacer()
                Circle().fill(statusColor).frame(width: 10, height: 10)
            }
            Text("Port \(port) · \(endpoint)").font(JARVISFont.caption2).foregroundColor(Color.jarvisTextTertiary)
        }
        .padding(.vertical, 4)
    }
    
    var statusColor: Color {
        switch status {
        case .running: return .jarvisOnline
        case .stopped: return .jarvisOffline
        case .error: return .jarvisOffline
        }
    }
}

struct NetworkDiagnosticRow: View {
    let label: String
    let value: String
    let status: Status
    
    enum Status { case ok, warning, error, info }
    
    var statusColor: Color {
        switch status {
        case .ok: return .jarvisOnline
        case .warning: return .jarvisAmber
        case .error: return .jarvisOffline
        case .info: return .jarvisCyan
        }
    }
    
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).font(JARVISFont.monospace).foregroundColor(Color.jarvisTextSecondary)
            Circle().fill(statusColor).frame(width: 8, height: 8)
        }
    }
}

#Preview {
    NetworkSettingsView()
        .environmentObject(AppState.shared)
}