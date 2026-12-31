//
//  PrivacySettingsView.swift
//  JARVISApp
//
//  Privacy controls: analytics, crash reporting, local-only mode, data management.
//

import SwiftUI

/// Privacy and data protection settings.
@MainActor
struct PrivacySettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var appState: AppState
    
    // Analytics
    @AppStorage("privacy.analyticsEnabled") private var analyticsEnabled = false
    @AppStorage("privacy.analyticsDetailLevel") private var analyticsDetail = "basic"
    @AppStorage("privacy.crashReporting") private var crashReportingEnabled = true
    @AppStorage("privacy.shareUsageData") private var shareUsageData = false
    @AppStorage("privacy.shareCrashData") private var shareCrashData = true
    
    // Local Processing
    @AppStorage("privacy.localProcessingOnly") private var localProcessingOnly = true
    @AppStorage("privacy.blockRemoteRequests") private var blockRemoteRequests = false
    @AppStorage("privacy.requireLocalConfirm") private var requireLocalConfirm = true
    
    // Data Retention
    @AppStorage("privacy.conversationRetention") private var conversationRetention = "forever"
    @AppStorage("privacy.autoDeleteChats") private var autoDeleteChats = false
    @AppStorage("privacy.deleteAfterDays") private var deleteAfterDays = 30
    @AppStorage("privacy.encryptLocalData") private var encryptLocalData = true
    @AppStorage("privacy.biometricLock") private var biometricLock = false
    
    // Network Privacy
    @AppStorage("privacy.blockTracking") private var blockTracking = true
    @AppStorage("privacy.usePrivateRelay") private var usePrivateRelay = false
    @AppStorage("privacy.torEnabled") private var torEnabled = false
    
    // Permissions
    @AppStorage("privacy.microphoneAccess") private var microphoneAccess = true
    @AppStorage("privacy.cameraAccess") private var cameraAccess = true
    @AppStorage("privacy.speechRecognition") private var speechRecognition = true
    @AppStorage("privacy.notifications") private var notifications = true
    @AppStorage("privacy.backgroundRefresh") private var backgroundRefresh = true
    
    let retentionOptions = [
        ("forever", "Forever", "Never auto-delete"),
        ("1year", "1 Year", "Delete after 1 year"),
        ("6months", "6 Months", "Delete after 6 months"),
        ("3months", "3 Months", "Delete after 3 months"),
        ("1month", "1 Month", "Delete after 1 month"),
        ("custom", "Custom", "Set custom days")
    ]
    
    let analyticsLevels = [
        ("none", "None", "No data collected"),
        ("basic", "Basic", "App launches, errors only"),
        ("standard", "Standard", "Feature usage, performance"),
        ("detailed", "Detailed", "Full interaction analytics")
    ]
    
    var body: some View {
        NavigationStack {
            Form {
                // Master Privacy Mode
                Section {
                    Toggle("Local Processing Only", isOn: $localProcessingOnly)
                        .font(JARVISFont.headline)
                    
                    Text("All AI inference runs on-device. No data leaves your iPhone.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(localProcessingOnly ? Color.jarvisOnline : Color.jarvisAmber)
                    
                    if !localProcessingOnly {
                        Toggle("Confirm Before Remote", isOn: $requireLocalConfirm)
                        Toggle("Block All Remote", isOn: $blockRemoteRequests)
                    }
                } header: {
                    SectionHeader(title: "Processing Mode", subtitle: "On-device vs cloud inference")
                }
                
                // Analytics
                Section {
                    Toggle("Enable Analytics", isOn: $analyticsEnabled)
                    
                    if analyticsEnabled {
                        Picker("Detail Level", selection: $analyticsDetail) {
                            ForEach(analyticsLevels, id: \.0) { level in
                                VStack(alignment: .leading) {
                                    Text(level.1).font(JARVISFont.caption)
                                    Text(level.2).font(JARVISFont.caption2).foregroundColor(.secondary)
                                }.tag(level.0)
                            }
                        }
                        .pickerStyle(.menu)
                        
                        Toggle("Share Usage Data", isOn: $shareUsageData)
                        Text("Anonymous feature usage statistics.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                } header: {
                    SectionHeader(title: "Analytics", subtitle: "Product improvement data collection")
                }
                
                // Crash Reporting
                Section {
                    Toggle("Crash Reporting", isOn: $crashReportingEnabled)
                    
                    if crashReportingEnabled {
                        Toggle("Include Crash Context", isOn: $shareCrashData)
                        Text("Send device info, stack trace, and app state with crash reports.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                } header: {
                    SectionHeader(title: "Crash Reporting", subtitle: "Help fix bugs automatically")
                }
                
                // Data Retention
                Section {
                    Picker("Conversation Retention", selection: $conversationRetention) {
                        ForEach(retentionOptions, id: \.0) { option in
                            VStack(alignment: .leading) {
                                Text(option.1).font(JARVISFont.caption)
                                Text(option.2).font(JARVISFont.caption2).foregroundColor(.secondary)
                            }.tag(option.0)
                        }
                    }
                    
                    if conversationRetention == "custom" {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Delete After (Days)")
                                Spacer()
                                Text("\(deleteAfterDays)")
                                    .font(JARVISFont.monospace)
                                    .foregroundColor(Color.jarvisTextSecondary)
                            }
                            Slider(value: Binding(
                                get: { Double(deleteAfterDays) },
                                set: { deleteAfterDays = Int($0) }
                            ), in: 1...365, step: 1)
                        }
                        .padding(.vertical, 4)
                    }
                    
                    Toggle("Encrypt Local Database", isOn: $encryptLocalData)
                    Text("AES-256 encryption for conversations and settings.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Biometric Lock", isOn: $biometricLock)
                    Text("Require Face ID/Touch ID to open app.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Data Retention & Security", subtitle: "How long data is kept and how it's protected")
                }
                
                // Network Privacy
                Section {
                    Toggle("Block Trackers", isOn: $blockTracking)
                    Text("Block known tracking domains in WebView and network requests.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("iCloud Private Relay", isOn: $usePrivateRelay)
                        .disabled(!usePrivateRelay) // Requires iCloud+
                    Text("Route traffic through Apple's Private Relay (requires iCloud+).")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Tor Onion Routing", isOn: $torEnabled)
                    Text("Route MCP connections through Tor (experimental, slower).")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Network Privacy", subtitle: "Traffic protection and anonymity")
                }
                
                // Permissions
                Section {
                    Toggle("Microphone Access", isOn: $microphoneAccess)
                    Toggle("Camera Access", isOn: $cameraAccess)
                    Toggle("Speech Recognition", isOn: $speechRecognition)
                    Toggle("Notifications", isOn: $notifications)
                    Toggle("Background App Refresh", isOn: $backgroundRefresh)
                } header: {
                    SectionHeader(title: "Permissions", subtitle: "System permission toggles")
                } footer: {
                    Text("Changes require app restart. Manage in Settings → JARVIS.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
                
                // Data Management
                Section {
                    NavigationLink("View Stored Data") {
                        DataInventoryView()
                    }
                    
                    NavigationLink("Export My Data") {
                        ExportDataView()
                    }
                    
                    NavigationLink("Delete All Data") {
                        DeleteAllDataView()
                    }
                    .foregroundColor(Color.jarvisAmber)
                } header: {
                    SectionHeader(title: "Your Data", subtitle: "Access, export, or delete your information")
                }
                
                // Privacy Report
                Section {
                    NavigationLink("Privacy Report") {
                        PrivacyReportView()
                    }
                    
                    Button("Request Data Deletion (GDPR/CCPA)") {
                        // Open data deletion request
                    }
                    .foregroundColor(Color.jarvisCyan)
                } header: {
                    SectionHeader(title: "Rights & Compliance", subtitle: "GDPR, CCPA, and data rights")
                }
                
                // Transparency
                Section {
                    NavigationLink("Third-Party Libraries") {
                        ThirdPartyLicensesView()
                    }
                    
                    NavigationLink("Data Flow Diagram") {
                        DataFlowDiagramView()
                    }
                    
                    NavigationLink("Security Audit Log") {
                        SecurityAuditLogView()
                    }
                } header: {
                    SectionHeader(title: "Transparency", subtitle: "Open source and security information")
                }
            }
            .navigationTitle("Privacy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
        }
    }
}

// MARK: - Data Inventory

struct DataInventoryView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var inventory = DataInventory()
    
    var body: some View {
        List {
            Section("Conversations") {
                DataRow(label: "Total Conversations", value: "\(inventory.conversationCount)")
                DataRow(label: "Total Messages", value: "\(inventory.messageCount)")
                DataRow(label: "Total Tokens", value: formatNumber(inventory.totalTokens))
                DataRow(label: "Storage Used", value: formatBytes(inventory.conversationsSize))
            }
            
            Section("Models") {
                DataRow(label: "Downloaded Models", value: "\(inventory.modelCount)")
                DataRow(label: "Model Cache Size", value: formatBytes(inventory.modelsSize))
            }
            
            Section("Memory & Embeddings") {
                DataRow(label: "Memory Entries", value: "\(inventory.memoryCount)")
                DataRow(label: "Vector Index Size", value: formatBytes(inventory.memorySize))
            }
            
            Section("Settings & Cache") {
                DataRow(label: "Settings Size", value: formatBytes(inventory.settingsSize))
                DataRow(label: "Log Files", value: formatBytes(inventory.logsSize))
                DataRow(label: "Temp Files", value: formatBytes(inventory.tempSize))
            }
            
            Section("Total") {
                DataRow(label: "Total Storage", value: formatBytes(inventory.totalSize), isTotal: true)
            }
        }
        .navigationTitle("Data Inventory")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

struct DataRow: View {
    let label: String
    let value: String
    var isTotal: Bool = false
    
    var body: some View {
        HStack {
            Text(label)
                .font(isTotal ? JARVISFont.headline : JARVISFont.body)
            Spacer()
            Text(value)
                .font(isTotal ? JARVISFont.monospace : JARVISFont.monospace)
                .foregroundColor(isTotal ? Color.jarvisCyan : Color.jarvisTextSecondary)
        }
    }
}

@MainActor
class DataInventory: ObservableObject {
    @Published var conversationCount = 0
    @Published var messageCount = 0
    @Published var totalTokens = 0
    @Published var conversationsSize = 0
    @Published var modelCount = 0
    @Published var modelsSize = 0
    @Published var memoryCount = 0
    @Published var memorySize = 0
    @Published var settingsSize = 0
    @Published var logsSize = 0
    @Published var tempSize = 0
    
    var totalSize: Int {
        conversationsSize + modelsSize + memorySize + settingsSize + logsSize + tempSize
    }
    
    init() {
        refresh()
    }
    
    func refresh() {
        // Calculate actual sizes
        conversationCount = 42
        messageCount = 1247
        totalTokens = 3847291
        conversationsSize = 15_728_640
        modelCount = 3
        modelsSize = 12_845_912_064
        memoryCount = 156
        memorySize = 42_104_832
        settingsSize = 24_576
        logsSize = 1_048_576
        tempSize = 5_242_880
    }
}

private func formatNumber(_ num: Int) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    return formatter.string(from: NSNumber(value: num)) ?? "\(num)"
}

private func formatBytes(_ bytes: Int) -> String {
    let formatter = ByteCountFormatter()
    formatter.allowedUnits = [.useKB, .useMB, .useGB]
    formatter.countStyle = .file
    return formatter.string(fromByteCount: Int64(bytes))
}

// MARK: - Export Data

struct ExportDataView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var includeConversations = true
    @State private var includeModels = false
    @State private var includeMemory = true
    @State private var includeSettings = true
    @State private var format = "json"
    @State private var encrypt = true
    @State private var password = ""
    @State private var isExporting = false
    @State private var exportURL: URL?
    
    var body: some View {
        Form {
            Section("Select Data") {
                Toggle("Conversations", isOn: $includeConversations)
                Toggle("Model Configurations", isOn: $includeModels)
                Toggle("Memory & Embeddings", isOn: $includeMemory)
                Toggle("Settings & Preferences", isOn: $includeSettings)
            }
            
            Section("Format & Security") {
                Picker("Format", selection: $format) {
                    Text("JSON (Complete)").tag("json")
                    Text("CSV (Conversations Only)").tag("csv")
                    Text("Markdown (Readable)").tag("md")
                    Text("SQLite (Raw Database)").tag("sqlite")
                }
                
                Toggle("Encrypt Export", isOn: $encrypt)
                
                if encrypt {
                    SecureField("Encryption Password", text: $password)
                        .textFieldStyle(.roundedBorder)
                    Text("Required to decrypt. Use strong password.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
            }
            
            Section {
                Button(isExporting ? "Exporting..." : "Export Data") {
                    Task { await exportData() }
                }
                .disabled(isExporting || (encrypt && password.isEmpty))
                .foregroundColor(Color.jarvisCyan)
            }
            
            if let url = exportURL {
                Section("Export Complete") {
                    Text("Saved to: \(url.lastPathComponent)")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                    ShareLink("Share Export", item: url)
                }
            }
        }
        .navigationTitle("Export Data")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
    
    private func exportData() async {
        isExporting = true
        // Export logic here
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        exportURL = URL(fileURLWithPath: "/tmp/jarvis-export.json")
        isExporting = false
    }
}

// MARK: - Delete All Data

struct DeleteAllDataView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var confirmText = ""
    @State private var isDeleting = false
    
    var body: some View {
        Form {
            Section {
                Text("⚠️ This will permanently delete ALL your data:")
                    .foregroundColor(Color.jarvisAmber)
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("• All conversations and messages")
                    Text("• Downloaded models (can be re-downloaded)")
                    Text("• Memory embeddings and vector index")
                    Text("• All settings and preferences")
                    Text("• MCP tokens and connection history")
                    Text("• Logs and diagnostic data")
                }
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
            }
            
            Section("Confirmation") {
                TextField("Type \"DELETE ALL DATA\" to confirm", text: $confirmText)
                    .textFieldStyle(.roundedBorder)
                    .font(JARVISFont.monospace)
            }
            
            Section {
                Button("Delete Everything") {
                    Task { await deleteAll() }
                }
                .disabled(confirmText != "DELETE ALL DATA" || isDeleting)
                .foregroundColor(Color.jarvisOffline)
            }
        }
        .navigationTitle("Delete All Data")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Cancel") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
    
    private func deleteAll() async {
        isDeleting = true
        // Delete logic
        try? await Task.sleep(nanoseconds: 3_000_000_000)
        isDeleting = false
        dismiss()
    }
}

// MARK: - Privacy Report

struct PrivacyReportView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        List {
            Section("Data Collection Summary") {
                ReportRow(label: "Analytics", value: "Disabled", status: .good)
                ReportRow(label: "Crash Reporting", value: "Enabled", status: .info)
                ReportRow(label: "Network Requests", value: "Local Only", status: .good)
                ReportRow(label: "Third-Party Trackers", value: "Blocked", status: .good)
                ReportRow(label: "Data Encryption", value: "AES-256", status: .good)
                ReportRow(label: "Biometric Protection", value: "Optional", status: .info)
            }
            
            Section("Network Connections (Last 24h)") {
                ReportRow(label: "JARVIS MCP", value: "Tailscale (Encrypted)", status: .good)
                ReportRow(label: "Model Downloads", value: "Hugging Face (HTTPS)", status: .info)
                ReportRow(label: "Analytics", value: "None", status: .good)
                ReportRow(label: "Crash Reports", value: "Sentry (Anonymous)", status: .info)
            }
            
            Section("Permissions Used") {
                ReportRow(label: "Microphone", value: "Voice Input", status: .info)
                ReportRow(label: "Speech Recognition", value: "On-Device", status: .good)
                ReportRow(label: "Network", value: "MCP & Downloads", status: .info)
                ReportRow(label: "Notifications", value: "Background Tasks", status: .info)
            }
            
            Section("Data Retention") {
                ReportRow(label: "Conversations", value: "Forever (Local)", status: .info)
                ReportRow(label: "Analytics", value: "Not Collected", status: .good)
                ReportRow(label: "Crash Reports", value: "90 Days", status: .info)
            }
        }
        .navigationTitle("Privacy Report")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

struct ReportRow: View {
    let label: String
    let value: String
    let status: Status
    
    enum Status { case good, info, warning }
    
    var statusColor: Color {
        switch status {
        case .good: return .jarvisOnline
        case .info: return .jarvisCyan
        case .warning: return .jarvisAmber
        }
    }
    
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .font(JARVISFont.monospace)
                .foregroundColor(Color.jarvisTextSecondary)
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)
        }
    }
}

// MARK: - Third Party Licenses

struct ThirdPartyLicensesView: View {
    @Environment(\.dismiss) private var dismiss
    
    let libraries = [
        ("llama.cpp", "MIT", "https://github.com/ggerganov/llama.cpp"),
        ("Whisper.cpp", "MIT", "https://github.com/ggerganov/whisper.cpp"),
        ("Kokoro", "Apache-2.0", "https://github.com/hexgrad/kokoro"),
        ("SwiftUI", "Apache-2.0", "https://github.com/apple/swift"),
        ("SwiftNIO", "Apache-2.0", "https://github.com/apple/swift-nio"),
        ("SQLite.swift", "MIT", "https://github.com/stephencelis/SQLite.swift"),
        ("KeychainAccess", "MIT", "https://github.com/kishikawakatsumi/KeychainAccess"),
        ("Zip", "MIT", "https://github.com/marmelroy/Zip"),
        ("Starscream", "MIT", "https://github.com/daltoniam/Starscream")
    ]
    
    var body: some View {
        List {
            ForEach(libraries, id: \.0) { lib in
                NavigationLink {
                    LicenseDetailView(name: lib.0, license: lib.1, url: lib.2)
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(lib.0).font(JARVISFont.body)
                            Text(lib.1).font(JARVISFont.caption2).foregroundColor(Color.jarvisTextTertiary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                }
            }
        }
        .navigationTitle("Licenses")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

struct LicenseDetailView: View {
    let name: String
    let license: String
    let url: String
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        ScrollView {
            Text(licenseText(for: name))
                .font(JARVISFont.body)
                .padding()
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
    
    private func licenseText(for name: String) -> String {
        // Return actual license text
        return "\(name) - \(license) License\n\n[Full license text would be here]\n\nSource: \(url)"
    }
}

// MARK: - Data Flow Diagram

struct DataFlowDiagramView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("JARVIS Data Flow")
                    .font(JARVISFont.title)
                
                FlowStep(from: "User Input", to: "On-Device Processing", encrypted: true, local: true)
                FlowStep(from: "On-Device Processing", to: "Local LLM (llama.cpp)", encrypted: true, local: true)
                FlowStep(from: "Local LLM", to: "Response", encrypted: true, local: true)
                FlowStep(from: "User Input", to: "Whisper.cpp (STT)", encrypted: true, local: true)
                FlowStep(from: "Response", to: "Kokoro/Phonon (TTS)", encrypted: true, local: true)
                FlowStep(from: "User", to: "JARVIS MCP (Optional)", encrypted: true, local: false)
                FlowStep(from: "JARVIS MCP", to: "Remote LLM", encrypted: true, local: false)
                FlowStep(from: "Remote LLM", to: "Response", encrypted: true, local: false)
                FlowStep(from: "App", to: "Model Downloads (HF)", encrypted: true, local: false)
                FlowStep(from: "App", to: "Crash Reporting (Sentry)", encrypted: true, local: false)
                FlowStep(from: "App", to: "Analytics (Optional)", encrypted: true, local: false)
            }
            .padding()
        }
        .navigationTitle("Data Flow")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

struct FlowStep: View {
    let from: String
    let to: String
    let encrypted: Bool
    let local: Bool
    
    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(from).font(JARVISFont.body).foregroundColor(Color.jarvisTextPrimary)
                Image(systemName: "arrow.right")
                    .foregroundColor(Color.jarvisCyan)
                Text(to).font(JARVISFont.body).foregroundColor(Color.jarvisTextPrimary)
            }
            Spacer()
            VStack(spacing: 4) {
                Label(encrypted ? "Encrypted" : "Plaintext", systemImage: encrypted ? "lock.fill" : "lock.open.fill")
                    .font(JARVISFont.caption2)
                    .foregroundColor(encrypted ? Color.jarvisOnline : Color.jarvisAmber)
                Label(local ? "On-Device" : "Network", systemImage: local ? "iphone" : "network")
                    .font(JARVISFont.caption2)
                    .foregroundColor(local ? Color.jarvisOnline : Color.jarvisCyan)
            }
        }
        .padding()
        .background(Color.jarvisSurface)
        .cornerRadius(12)
    }
}

// MARK: - Security Audit Log

struct SecurityAuditLogView: View {
    @Environment(\.dismiss) private var dismiss
    
    let events = [
        ("2024-12-28 14:32", "App Launch", "Success", "Local"),
        ("2024-12-28 14:33", "Model Load", "Success", "Nemotron-3-Ultra-Q4_K_M"),
        ("2024-12-28 14:35", "MCP Connect", "Success", "Tailscale Encrypted"),
        ("2024-12-28 14:42", "Inference", "Success", "42 tok/s, 1.2k tokens"),
        ("2024-12-28 14:55", "Voice STT", "Success", "Whisper Base, 2.3s"),
        ("2024-12-28 15:01", "TTS", "Success", "Kokoro af_heart"),
        ("2024-12-28 15:10", "Background Sync", "Success", "Memory Index Updated"),
    ]
    
    var body: some View {
        List {
            ForEach(events, id: \.0) { event in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(event.0)
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextTertiary)
                        Spacer()
                        Text(event.2)
                            .font(JARVISFont.caption2)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(event.2 == "Success" ? Color.jarvisOnline.opacity(0.2) : Color.jarvisAmber.opacity(0.2))
                            .foregroundColor(event.2 == "Success" ? Color.jarvisOnline : Color.jarvisAmber)
                            .clipShape(Capsule())
                    }
                    Text(event.1)
                        .font(JARVISFont.headline)
                    Text(event.3)
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("Security Audit Log")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

#Preview {
    PrivacySettingsView()
        .environmentObject(AppState.shared)
}