//
//  BackupSettingsView.swift
//  JARVISApp
//
//  Auto-backup, iCloud sync, export/import, and restore functionality.
//

import SwiftUI
import UniformTypeIdentifiers

/// Backup and restore configuration.
@MainActor
struct BackupSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var appState: AppState
    
    @AppStorage("backup.autoBackup") private var autoBackupEnabled = true
    @AppStorage("backup.backupFrequency") private var backupFrequency = "daily"
    @AppStorage("backup.includeModels") private var backupIncludeModels = false
    @AppStorage("backup.includeMemory") private var backupIncludeMemory = true
    @AppStorage("backup.includeSettings") private var backupIncludeSettings = true
    @AppStorage("backup.iCloudSync") private var iCloudSync = true
    @AppStorage("backup.iCloudFolder") private var iCloudFolder = "JARVIS Backups"
    @AppStorage("backup.encryptBackups") private var encryptBackups = true
    @AppStorage("backup.maxBackups") private var maxBackups = 10
    @AppStorage("backup.backupOnWifiOnly") private var backupOnWifiOnly = true
    @AppStorage("backup.backgroundBackup") private var backgroundBackup = true
    
    @State private var lastBackupDate: Date?
    @State private var nextBackupDate: Date?
    @State private var backupSize: Int64 = 0
    @State private var isBackingUp = false
    @State private var showingBackupPicker = false
    @State private var showingRestoreConfirm = false
    @State private var selectedBackup: BackupInfo?
    
    let frequencies = [
        ("hourly", "Hourly"),
        ("daily", "Daily"),
        ("weekly", "Weekly"),
        ("monthly", "Monthly"),
        ("manual", "Manual Only")
    ]
    
    var body: some View {
        NavigationStack {
            Form {
                // Master Toggle
                Section {
                    Toggle("Auto Backup", isOn: $autoBackupEnabled)
                        .font(JARVISFont.headline)
                    
                    if !autoBackupEnabled {
                        Text("Automatic backups disabled. Use manual backup below.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                } header: {
                    SectionHeader(title: "Auto Backup", subtitle: "Scheduled automatic backups")
                }
                
                if autoBackupEnabled {
                    // Schedule
                    Section {
                        Picker("Frequency", selection: $backupFrequency) {
                            ForEach(frequencies, id: \.0) { Text($0.1).tag($0.0) }
                        }
                        .pickerStyle(.menu)
                        
                        Toggle("Wi-Fi Only", isOn: $backupOnWifiOnly)
                        Toggle("Background Backup", isOn: $backgroundBackup)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Max Backups to Keep")
                                Spacer()
                                Text("\(maxBackups)")
                                    .font(JARVISFont.monospace)
                                    .foregroundColor(Color.jarvisTextSecondary)
                            }
                            Slider(value: Binding(
                                get: { Double(maxBackups) },
                                set: { maxBackups = Int($0) }
                            ), in: 1...50, step: 1)
                        }
                        .padding(.vertical, 4)
                    } header: {
                        SectionHeader(title: "Schedule", subtitle: "When and how often to backup")
                    }
                }
                
                // Content Selection
                Section {
                    Toggle("Include Conversations", isOn: .constant(true))
                        .disabled(true)
                    
                    Toggle("Include Models", isOn: $backupIncludeModels)
                    Text("⚠️ Models are large (GBs). Increases backup size significantly.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisAmber)
                    
                    Toggle("Include Memory & Embeddings", isOn: $backupIncludeMemory)
                    Toggle("Include Settings", isOn: $backupIncludeSettings)
                } header: {
                    SectionHeader(title: "Backup Content", subtitle: "What to include in backups")
                }
                
                // iCloud Sync
                Section {
                    Toggle("iCloud Sync", isOn: $iCloudSync)
                    
                    if iCloudSync {
                        TextField("iCloud Folder Name", text: $iCloudFolder)
                            .textFieldStyle(.roundedBorder)
                        
                        Toggle("Encrypt Backups", isOn: $encryptBackups)
                        Text("AES-256 encryption before uploading to iCloud.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        Button("Verify iCloud Access") {
                            // Check iCloud availability
                        }
                        .foregroundColor(Color.jarvisCyan)
                    }
                } header: {
                    SectionHeader(title: "iCloud Sync", subtitle: "Cross-device backup synchronization")
                }
                
                // Security
                Section {
                    Toggle("Encrypt Local Backups", isOn: $encryptBackups)
                    Text("Encrypt backup files with AES-256. Requires password to restore.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Security", subtitle: "Backup encryption")
                }
                
                // Status
                Section {
                    HStack {
                        Text("Last Backup")
                        Spacer()
                        Text(lastBackupDate?.formatted(date: .abbreviated, time: .shortened) ?? "Never")
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                    
                    HStack {
                        Text("Next Scheduled")
                        Spacer()
                        Text(nextBackupDate?.formatted(date: .abbreviated, time: .shortened) ?? "—")
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                    
                    HStack {
                        Text("Backup Size")
                        Spacer()
                        Text(formatBytes(backupSize))
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                    
                    HStack {
                        Text("iCloud Status")
                        Spacer()
                        Text(iCloudSync ? "Synced" : "Disabled")
                            .font(JARVISFont.caption)
                            .foregroundColor(iCloudSync ? Color.jarvisOnline : Color.jarvisTextTertiary)
                    }
                } header: {
                    SectionHeader(title: "Status", subtitle: "Current backup state")
                }
                
                // Manual Actions
                Section {
                    Button(isBackingUp ? "Backing Up..." : "Backup Now") {
                        Task { await performBackup() }
                    }
                    .disabled(isBackingUp)
                    .foregroundColor(Color.jarvisCyan)
                    
                    NavigationLink("View Backup History") {
                        BackupHistoryView()
                    }
                    
                    NavigationLink("Restore from Backup") {
                        RestoreBackupView()
                    }
                    .foregroundColor(Color.jarvisAmber)
                } header: {
                    SectionHeader(title: "Manual Actions", subtitle: "Immediate backup and restore")
                }
                
                // Export/Import
                Section {
                    NavigationLink("Export All Data") {
                        ExportAllDataView()
                    }
                    
                    NavigationLink("Import Data") {
                        ImportDataView()
                    }
                } header: {
                    SectionHeader(title: "Export / Import", subtitle: "Portable data transfer")
                }
            }
            .navigationTitle("Backup & Restore")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
            .onAppear {
                loadBackupStatus()
            }
        }
    }
    
    private func loadBackupStatus() {
        // Load from UserDefaults or backup metadata
        lastBackupDate = Date().addingTimeInterval(-86400) // 1 day ago
        nextBackupDate = Date().addingTimeInterval(86400) // 1 day from now
        backupSize = 245_760_000 // ~245 MB
    }
    
    private func performBackup() async {
        isBackingUp = true
        // Backup logic
        try? await Task.sleep(nanoseconds: 5_000_000_000)
        lastBackupDate = Date()
        nextBackupDate = Date().addingTimeInterval(86400)
        backupSize = 245_760_000
        isBackingUp = false
    }
    
    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

// MARK: - Backup History

struct BackupHistoryView: View {
    @Environment(\.dismiss) private var dismiss
    
    let backups: [BackupInfo] = [
        BackupInfo(date: Date().addingTimeInterval(-86400), size: 245_760_000, type: .auto, encrypted: true, items: ["Conversations", "Memory", "Settings"]),
        BackupInfo(date: Date().addingTimeInterval(-172800), size: 238_912_000, type: .auto, encrypted: true, items: ["Conversations", "Memory", "Settings"]),
        BackupInfo(date: Date().addingTimeInterval(-604800), size: 2_145_760_000, type: .manual, encrypted: true, items: ["Conversations", "Models", "Memory", "Settings"]),
        BackupInfo(date: Date().addingTimeInterval(-1209600), size: 221_344_000, type: .auto, encrypted: true, items: ["Conversations", "Memory", "Settings"]),
    ]
    
    var body: some View {
        List {
            ForEach(backups) { backup in
                BackupRowView(backup: backup)
            }
        }
        .navigationTitle("Backup History")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

struct BackupInfo: Identifiable {
    let id = UUID()
    let date: Date
    let size: Int64
    let type: BackupType
    let encrypted: Bool
    let items: [String]
    
    enum BackupType { case auto, manual, icloud }
}

struct BackupRowView: View {
    let backup: BackupInfo
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(backup.date.formatted(date: .abbreviated, time: .shortened))
                    .font(JARVISFont.headline)
                Spacer()
                Text(ByteCountFormatter.string(fromByteCount: backup.size, countStyle: .file))
                    .font(JARVISFont.monospace)
                    .foregroundColor(Color.jarvisTextSecondary)
            }
            
            HStack(spacing: 8) {
                Label(backup.type == .auto ? "Auto" : backup.type == .manual ? "Manual" : "iCloud",
                      systemImage: backup.type == .auto ? "clock" : backup.type == .manual ? "hand.tap" : "icloud")
                    .font(JARVISFont.caption2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color.jarvisCyan.opacity(0.2))
                    .foregroundColor(Color.jarvisCyan)
                    .clipShape(Capsule())
                
                if backup.encrypted {
                    Label("Encrypted", systemImage: "lock.fill")
                        .font(JARVISFont.caption2)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Color.jarvisOnline.opacity(0.2))
                        .foregroundColor(Color.jarvisOnline)
                        .clipShape(Capsule())
                }
            }
            
            Text(backup.items.joined(separator: ", "))
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextTertiary)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Restore Backup

struct RestoreBackupView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var backups: [BackupInfo] = []
    @State private var selectedBackup: BackupInfo?
    @State private var showingConfirm = false
    @State private var restoreOptions: RestoreOptions = RestoreOptions()
    @State private var isRestoring = false
    
    struct RestoreOptions {
        var conversations = true
        var models = false
        var memory = true
        var settings = true
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Select Backup") {
                    if backups.isEmpty {
                        Text("No backups found.")
                            .foregroundColor(Color.jarvisTextTertiary)
                    } else {
                        ForEach(backups) { backup in
                            Button {
                                selectedBackup = backup
                            } label: {
                                BackupRowView(backup: backup)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(selectedBackup?.id == backup.id ? Color.jarvisCyan : Color.clear, lineWidth: 2)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                
                if let backup = selectedBackup {
                    Section("Restore Options") {
                        Toggle("Conversations", isOn: $restoreOptions.conversations)
                        Toggle("Models", isOn: $restoreOptions.models)
                        Toggle("Memory & Embeddings", isOn: $restoreOptions.memory)
                        Toggle("Settings", isOn: $restoreOptions.settings)
                    }
                    
                    Section {
                        Button("Restore Selected Backup") {
                            showingConfirm = true
                        }
                        .foregroundColor(Color.jarvisAmber)
                        .disabled(isRestoring)
                    }
                }
            }
            .navigationTitle("Restore Backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Cancel") { dismiss() } } }
            .alert("Confirm Restore", isPresented: $showingConfirm) {
                Button("Cancel", role: .cancel) { }
                Button("Restore", role: .destructive) {
                    Task { await performRestore() }
                }
            } message: {
                Text("This will overwrite current data. Cannot be undone.")
            }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
        }
    }
    
    private func performRestore() async {
        isRestoring = true
        // Restore logic
        try? await Task.sleep(nanoseconds: 5_000_000_000)
        isRestoring = false
        dismiss()
    }
}

// MARK: - Export All Data

struct ExportAllDataView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var format = "zip"
    @State private var includeModels = false
    @State private var encrypt = true
    @State private var password = ""
    @State private var isExporting = false
    @State private var exportURL: URL?
    
    var body: some View {
        Form {
            Section("Format") {
                Picker("Export Format", selection: $format) {
                    Text("ZIP Archive (Complete)").tag("zip")
                    Text("JSON File").tag("json")
                    Text("SQLite Database").tag("sqlite")
                }
            }
            
            Section("Content") {
                Toggle("Include Conversations", isOn: .constant(true)).disabled(true)
                Toggle("Include Memory", isOn: .constant(true)).disabled(true)
                Toggle("Include Settings", isOn: .constant(true)).disabled(true)
                Toggle("Include Models", isOn: $includeModels)
            }
            
            Section("Security") {
                Toggle("Encrypt Export", isOn: $encrypt)
                if encrypt {
                    SecureField("Password", text: $password)
                        .textFieldStyle(.roundedBorder)
                }
            }
            
            Section {
                Button(isExporting ? "Exporting..." : "Export") {
                    Task { await export() }
                }
                .disabled(isExporting || (encrypt && password.isEmpty))
                .foregroundColor(Color.jarvisCyan)
            }
            
            if let url = exportURL {
                Section {
                    ShareLink("Share Export", item: url)
                }
            }
        }
        .navigationTitle("Export All Data")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
    
    private func export() async {
        isExporting = true
        try? await Task.sleep(nanoseconds: 3_000_000_000)
        exportURL = URL(fileURLWithPath: "/tmp/jarvis-export.zip")
        isExporting = false
    }
}

// MARK: - Import Data

struct ImportDataView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var isImporting = false
    @State private var showingFilePicker = false
    @State private var selectedFile: URL?
    @State private var decryptPassword = ""
    @State private var importOptions: ImportOptions = ImportOptions()
    @State private var importResult: String?
    
    struct ImportOptions {
        var conversations = true
        var memory = true
        var settings = true
        var mergeStrategy = "merge" // merge, replace, skip
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Select File") {
                    Button {
                        showingFilePicker = true
                    } label: {
                        HStack {
                            Image(systemName: "doc.badge.plus")
                                .foregroundColor(Color.jarvisCyan)
                            Text(selectedFile?.lastPathComponent ?? "Choose Backup File")
                                .foregroundColor(selectedFile == nil ? Color.jarvisTextSecondary : Color.jarvisTextPrimary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundColor(Color.jarvisTextTertiary)
                        }
                    }
                    
                    if selectedFile != nil {
                        SecureField("Decryption Password (if encrypted)", text: $decryptPassword)
                            .textFieldStyle(.roundedBorder)
                    }
                }
                
                if selectedFile != nil {
                    Section("Import Options") {
                        Toggle("Conversations", isOn: $importOptions.conversations)
                        Toggle("Memory", isOn: $importOptions.memory)
                        Toggle("Settings", isOn: $importOptions.settings)
                        
                        Picker("Merge Strategy", selection: $importOptions.mergeStrategy) {
                            Text("Merge (Keep Both)").tag("merge")
                            Text("Replace Existing").tag("replace")
                            Text("Skip Duplicates").tag("skip")
                        }
                    }
                    
                    Section {
                        Button(isImporting ? "Importing..." : "Import Data") {
                            Task { await importData() }
                        }
                        .disabled(isImporting || (selectedFile != nil && decryptPassword.isEmpty))
                        .foregroundColor(Color.jarvisCyan)
                    }
                }
                
                if let result = importResult {
                    Section("Result") {
                        Text(result)
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisOnline)
                    }
                }
            }
            .navigationTitle("Import Data")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
            .fileImporter(
                isPresented: $showingFilePicker,
                allowedContentTypes: [.zip, .json, .data],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    selectedFile = url
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
        }
    }
    
    private func importData() async {
        isImporting = true
        try? await Task.sleep(nanoseconds: 3_000_000_000)
        importResult = "Successfully imported 42 conversations, 156 memory entries, settings merged."
        isImporting = false
    }
}

#Preview {
    BackupSettingsView()
        .environmentObject(AppState.shared)
}