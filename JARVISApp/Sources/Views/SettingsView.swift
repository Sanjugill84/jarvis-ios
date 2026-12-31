//
//  SettingsView.swift
//  JARVISApp
//
//  App settings: inference parameters, connection mode, MCP token,
//  voice, and about info.
//

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @State private var showingTokenAlert = false
    @State private var tokenInput = ""

    var body: some View {
        List {
            Section("Inference Settings") {
                NavigationLink("Sampling Parameters") {
                    SamplingSettingsView()
                }
                NavigationLink("System Prompt") {
                    SystemPromptView()
                }
            }

            Section("Voice") {
                HStack {
                    Text("Enable Voice")
                    Spacer()
                    Text(appState.voiceEnabled ? "On" : "Off")
                        .foregroundColor(appState.voiceEnabled ? Color.jarvisOnline : Color.jarvisTextSecondary)
                }
                HStack {
                    Text("Voice Chat Mode")
                    Spacer()
                    Text(appState.voiceManager.isListening ? "Listening" : "Idle")
                        .foregroundColor(appState.voiceManager.isListening ? Color.red : Color.jarvisTextSecondary)
                }
                .disabled(true)
                Text("Speech synthesis and recognition via AVFoundation")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            Section("Connection Mode") {
                Picker("Mode", selection: $appState.connectionMode) {
                    ForEach(ConnectionMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue.capitalized).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("JARVIS MCP Server (Tailscale)") {
                HStack {
                    Text("Status")
                    Spacer()
                    HStack(spacing: 6) {
                        Circle()
                            .fill(appState.mcpConnected ? Color.jarvisOnline : Color.jarvisOffline)
                            .frame(width: 8, height: 8)
                        Text(appState.mcpConnected ? "Connected" : "Disconnected")
                            .font(.subheadline)
                            .foregroundColor(appState.mcpConnected ? Color.jarvisOnline : Color.jarvisTextSecondary)
                    }
                }

                if appState.mcpConnected {
                    Button("Disconnect") {
                        appState.mcpClient.disconnect()
                    }
                    .foregroundColor(Color.jarvisAmber)
                } else {
                    Button("Connect") {
                        showingTokenAlert = true
                    }
                    .foregroundColor(Color.jarvisCyan)
                }

                if let error = appState.mcpError, !error.isEmpty {
                    Text(error)
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisAmber)
                }

                Text("Endpoint: https://jarvis-ec2.taildddc83.ts.net:8444")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            }

            Section("Available MCP Tools") {
                if appState.mcpClient.availableTools.isEmpty {
                    Text("No tools discovered. Connect to JARVIS MCP first.")
                        .foregroundColor(Color.jarvisTextSecondary)
                        .italic()
                } else {
                    ForEach(appState.mcpClient.availableTools) { tool in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tool.name)
                                .font(.subheadline)
                                .fontWeight(.medium)
                            Text(tool.description)
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextSecondary)
                                .lineLimit(2)
                        }
                    }
                }
            }

            Section("Auto-Load") {
                Toggle("Load selected model on launch", isOn: Binding(
                    get: { InferenceSettings.shared.autoLoadOnLaunch },
                    set: { InferenceSettings.shared.autoLoadOnLaunch = $0 }
                ))
                Text("The last selected model will be loaded automatically when the app starts.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            Section("About") {
                HStack {
                    Text("App Version")
                    Spacer()
                    Text("2.1.0")
                        .foregroundColor(Color.jarvisTextSecondary)
                }
                HStack {
                    Text("Build")
                    Spacer()
                    Text("3")
                        .foregroundColor(Color.jarvisTextSecondary)
                }
                HStack {
                    Text("Bundle ID")
                    Spacer()
                    Text("com.sanju.jarvis.agi")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
                HStack {
                    Text("Signing")
                    Spacer()
                    Text("Unsigned (eSign)")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
                HStack {
                    Text("Runtime")
                    Spacer()
                    Text("llama.cpp b13368 · Swift 6")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
            }

            Section("Data Management") {
                NavigationLink("Export Conversations") {
                    ExportConversationsView()
                }
                NavigationLink("Import Conversations") {
                    ImportConversationsView()
                }
            }

            Section("Danger Zone") {
                Button("Reset All Settings", role: .destructive) {
                    InferenceSettings.shared.resetToDefaults()
                    _ = MCPKeychain.delete()
                    appState.mcpClient.disconnect()
                    appState.inferenceManager.cancelCurrentGeneration()
                }
                Button("Clear Model Cache", role: .destructive) {
                    Task {
                        await appState.inferenceManager.unloadModel()
                        appState.modelManager.refreshModels()
                    }
                }
            }
        }
        .navigationTitle("Settings")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .alert("MCP Auth Token", isPresented: $showingTokenAlert) {
            SecureField("Paste your JARVIS MCP token", text: $tokenInput)
            Button("Cancel", role: .cancel) { tokenInput = "" }
            Button("Connect") {
                if !tokenInput.isEmpty {
                    _ = MCPKeychain.store(tokenInput)
                    tokenInput = ""
                    Task {
                        await appState.mcpClient.connectToJarvisMCP(token: MCPKeychain.load())
                    }
                }
            }
        } message: {
            Text("Get your token from the JARVIS VM admin panel. Stored in iOS Keychain.")
        }
    }
}

// MARK: - Sampling Settings

struct SamplingSettingsView: View {
    @StateObject private var settings = InferenceSettings.shared

    var body: some View {
        Form {
            Section("Temperature") {
                HStack {
                    Text("0.0")
                    Slider(value: Binding(
                        get: { settings.temperature },
                        set: { settings.temperature = $0 }
                    ), in: 0.0...2.0)
                    Text(String(format: "%.2f", settings.temperature))
                        .font(JARVISFont.monospace)
                        .foregroundColor(Color.jarvisTextSecondary)
                        .frame(width: 50)
                }
                Text("Higher = more creative, lower = more focused. 0 = greedy.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            Section("Top-P (Nucleus)") {
                HStack {
                    Text("0.0")
                    Slider(value: Binding(
                        get: { settings.topP },
                        set: { settings.topP = $0 }
                    ), in: 0.05...1.0)
                    Text(String(format: "%.2f", settings.topP))
                        .font(JARVISFont.monospace)
                        .foregroundColor(Color.jarvisTextSecondary)
                        .frame(width: 50)
                }
                Text("Cumulative probability cutoff. 1.0 = all tokens.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            Section("Top-K") {
                HStack {
                    Text("0")
                    Slider(value: Binding(
                        get: { Double(settings.topK) },
                        set: { settings.topK = Int($0) }
                    ), in: 0...200)
                    Text("\(settings.topK)")
                        .font(JARVISFont.monospace)
                        .foregroundColor(Color.jarvisTextSecondary)
                        .frame(width: 50)
                }
                Text("Limit to K most likely tokens. 0 = no limit.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            Section("Min-P") {
                HStack {
                    Text("0.00")
                    Slider(value: Binding(
                        get: { settings.minP },
                        set: { settings.minP = $0 }
                    ), in: 0.0...1.0)
                    Text(String(format: "%.2f", settings.minP))
                        .font(JARVISFont.monospace)
                        .foregroundColor(Color.jarvisTextSecondary)
                        .frame(width: 50)
                }
                Text("Minimum probability relative to top token. 0 = disabled.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            Section("Repeat Penalty") {
                HStack {
                    Text("1.0")
                    Slider(value: Binding(
                        get: { settings.repeatPenalty },
                        set: { settings.repeatPenalty = $0 }
                    ), in: 1.0...1.5)
                    Text(String(format: "%.2f", settings.repeatPenalty))
                        .font(JARVISFont.monospace)
                        .foregroundColor(Color.jarvisTextSecondary)
                        .frame(width: 50)
                }
                Text("Penalize repeated tokens. 1.0 = none.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            Section("Max Tokens") {
                HStack {
                    Text("64")
                    Slider(value: Binding(
                        get: { Double(settings.maxTokens) },
                        set: { settings.maxTokens = Int($0) }
                    ), in: 64...4096)
                    Text("\(settings.maxTokens)")
                        .font(JARVISFont.monospace)
                        .foregroundColor(Color.jarvisTextSecondary)
                        .frame(width: 50)
                }
                Text("Maximum tokens to generate per response.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            Section("Context Length") {
                Picker("Context", selection: Binding(
                    get: { settings.contextLength },
                    set: { settings.contextLength = $0 }
                )) {
                    ForEach(settings.contextOptions, id: \.self) { option in
                        Text("\(option)").tag(option)
                    }
                }
                .pickerStyle(.segmented)
                Text("Larger contexts use more memory. Model reloads on change.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            Section("Thinking Mode") {
                Toggle("Enable thinking tokens", isOn: Binding(
                    get: { settings.enableThinking },
                    set: { settings.enableThinking = $0 }
                ))
                Text("When enabled, Qwen 3.5 will output reasoning in <think> tags before the answer. Requires Qwen 3.5 model.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            Section {
                Button("Reset to Defaults") {
                    settings.resetToDefaults()
                }
                .foregroundColor(Color.jarvisAmber)
            }
        }
        .navigationTitle("Sampling Parameters")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

// MARK: - System Prompt View

struct SystemPromptView: View {
    @StateObject private var settings = InferenceSettings.shared
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                TextEditor(text: Binding(
                    get: { settings.systemPrompt },
                    set: { settings.systemPrompt = $0 }
                ))
                .font(JARVISFont.body)
                .foregroundColor(Color.jarvisTextPrimary)
                .padding(16)
                .background(Color.jarvisSurfaceElevated)
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                )
                .frame(minHeight: 200)

                Text("This system prompt is prepended to every conversation. It defines JARVIS's personality and behavior.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal)

                Button("Restore Default") {
                    settings.systemPrompt = InferenceSettings.defaultSystemPrompt
                }
                .foregroundColor(Color.jarvisAmber)
            }
            .padding()
            .navigationTitle("System Prompt")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Export Conversations View

struct ExportConversationsView: View {
    @EnvironmentObject var appState: AppState
    @State private var selectedFormat: MemoryManager.ExportType = .json
    @State private var isExporting = false
    @State private var exportError: String?
    @State private var exportedURL: URL?
    @State private var showingShareSheet = false

    var body: some View {
        Form {
            Section("Format") {
                Picker("Export Format", selection: $selectedFormat) {
                    ForEach(MemoryManager.ExportType.allCases) { format in
                        Text(format.rawValue).tag(format)
                    }
                }
                .pickerStyle(.segmented)

                Text(formatDescription)
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            Section("Preview") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(appState.conversations.count) conversations")
                    Text("\(totalMessages) messages")
                    if let oldest = appState.conversations.last?.createdAt {
                        Text("Oldest: \(DateFormatter.short.string(from: oldest))")
                    }
                }
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
            }

            Section {
                Button {
                    export()
                } label: {
                    HStack {
                        if isExporting {
                            ProgressView().scaleEffect(0.8)
                        } else {
                            Image(systemName: "square.and.arrow.up")
                        }
                        Text(isExporting ? "Exporting..." : "Export & Share")
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(isExporting || appState.conversations.isEmpty)
            }

            if let url = exportedURL {
                Section("Exported File") {
                    HStack {
                        Image(systemName: selectedFormat == .json ? "doc.text" : "doc.plaintext")
                            .foregroundColor(Color.jarvisCyan)
                        VStack(alignment: .leading) {
                            Text(url.lastPathComponent)
                                .font(JARVISFont.caption)
                            Text("\(ByteCountFormatter.string(fromByteCount: Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0), countStyle: .file))")
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { showingShareSheet = true }
                }
            }
        }
        .navigationTitle("Export Conversations")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .alert("Export Error", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
            Button("OK") { exportError = nil }
        } message: {
            Text(exportError ?? "")
        }
        .sheet(isPresented: $showingShareSheet) {
            if let url = exportedURL {
                ShareSheet(items: [url])
            }
        }
    }

    private var formatDescription: String {
        switch selectedFormat {
        case .json:
            return "Full fidelity export with all metadata. Best for backups and importing to another device."
        case .markdown:
            return "Human-readable format. Good for reading, archiving, or sharing with non-technical users."
        }
    }

    private var totalMessages: Int {
        appState.conversations.reduce(0) { $0 + $1.messages.count }
    }

    private func export() {
        guard !appState.conversations.isEmpty else { return }
        isExporting = true
        exportError = nil

        Task {
            do {
                let tempDir = FileManager.default.temporaryDirectory
                let fileName = "jarvis-conversations-\(DateFormatter.iso8601FileName.string(from: Date())).\(selectedFormat.fileExtension)"
                let url = tempDir.appendingPathComponent(fileName)

                if selectedFormat == .json {
                    try appState.memoryManager.exportConversations(to: url)
                } else {
                    try appState.memoryManager.exportConversationsMarkdown(to: url)
                }

                await MainActor.run {
                    exportedURL = url
                    isExporting = false
                    showingShareSheet = true
                }
            } catch {
                await MainActor.run {
                    exportError = error.localizedDescription
                    isExporting = false
                }
            }
        }
    }
}

// MARK: - Import Conversations View

struct ImportConversationsView: View {
    @EnvironmentObject var appState: AppState
    @State private var mergeMode = true
    @State private var isImporting = false
    @State private var importError: String?
    @State private var importedCount = 0
    @State private var showingFileImporter = false

    var body: some View {
        Form {
            Section("Import Options") {
                Toggle("Merge with existing", isOn: $mergeMode)
                Text(mergeMode ? "Add new conversations, keep existing ones." : "Replace all conversations with imported data.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)

                Text("Supported formats: JSON (full fidelity) and Markdown (limited metadata).")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            Section("Current Data") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(appState.conversations.count) conversations")
                    Text("\(appState.conversations.reduce(0) { $0 + $1.messages.count }) messages")
                }
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
            }

            Section {
                Button {
                    showingFileImporter = true
                } label: {
                    HStack {
                        if isImporting {
                            ProgressView().scaleEffect(0.8)
                        } else {
                            Image(systemName: "square.and.arrow.down")
                        }
                        Text(isImporting ? "Importing..." : "Select File to Import")
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(isImporting)
            }

            if importedCount > 0 {
                Section("Result") {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(Color.jarvisOnline)
                        Text("Imported \(importedCount) conversation\(importedCount == 1 ? "" : "s")")
                    }
                }
            }
        }
        .navigationTitle("Import Conversations")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .alert("Import Error", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK") { importError = nil }
        } message: {
            Text(importError ?? "")
        }
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: [.json, .plainText],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                importFile(url)
            }
        }
    }

    private func importFile(_ url: URL) {
        isImporting = true
        importError = nil
        importedCount = 0

        Task {
            do {
                let count = try appState.memoryManager.importConversations(from: url, merge: mergeMode)
                await MainActor.run {
                    importedCount = count
                    isImporting = false
                    appState.conversations = appState.memoryManager.allConversations
                }
            } catch {
                await MainActor.run {
                    importError = error.localizedDescription
                    isImporting = false
                }
            }
        }
    }
}

// MARK: - Share Sheet

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - DateFormatter Extensions

private extension DateFormatter {
    static let iso8601: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSZZZZZ"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    static let iso8601FileName: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    static let short: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}