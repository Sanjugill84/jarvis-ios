import SwiftUI

/// Settings view for JARVIS
struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var settingsManager: SettingsManager
    @EnvironmentObject var voiceManager: VoiceManager
    @State private var showingExportSheet = false
    @State private var showingImportPicker = false
    @State private var showingResetAlert = false
    @State private var exportData: Data?

    var body: some View {
        NavigationStack {
            List {
                // General
                Section("General") {
                    Picker("Theme", selection: $settingsManager.appTheme) {
                        ForEach(AppTheme.allCases, id: \.self) { theme in
                            Text(theme.rawValue).tag(theme)
                        }
                    }
                    .onChange(of: settingsManager.appTheme) { _, _ in
                        settingsManager.saveSettings()
                    }

                    Picker("Language", selection: $settingsManager.language) {
                        Text("English").tag("en")
                        Text("Spanish").tag("es")
                        Text("French").tag("fr")
                        Text("German").tag("de")
                        Text("Japanese").tag("ja")
                        Text("Chinese").tag("zh")
                    }
                    .onChange(of: settingsManager.language) { _, _ in
                        settingsManager.saveSettings()
                    }

                    Toggle("Haptic Feedback", isOn: $settingsManager.hapticFeedbackEnabled)
                        .onChange(of: settingsManager.hapticFeedbackEnabled) { _, _ in
                            settingsManager.saveSettings()
                        }

                    Toggle("Reduced Motion", isOn: $settingsManager.reducedMotionEnabled)
                        .onChange(of: settingsManager.reducedMotionEnabled) { _, _ in
                            settingsManager.saveSettings()
                        }
                }

                // Inference
                Section("Inference") {
                    NavigationLink("Inference Settings") {
                        InferenceSettingsView()
                            .environmentObject(appState)
                    }
                    
                    NavigationLink("Advanced Inference") {
                        AdvancedInferenceView()
                    }
                    
                    NavigationLink("Model Settings") {
                        ModelSettingsView()
                            .environmentObject(appState)
                    }
                    
                    Picker("Default Context Length", selection: $settingsManager.defaultContextLength) {
                        Text("2048").tag(2048)
                        Text("4096").tag(4096)
                        Text("8192").tag(8192)
                        Text("16384").tag(16384)
                        Text("32768").tag(32768)
                    }
                    .onChange(of: settingsManager.defaultContextLength) { _, _ in
                        settingsManager.saveSettings()
                        InferenceSettings.shared.contextLength = settingsManager.defaultContextLength
                    }

                    Picker("Default Quantization", selection: $settingsManager.defaultQuantization) {
                        Text("Q4_K_M (Balanced)").tag("Q4_K_M")
                        Text("Q5_K_M (Higher Quality)").tag("Q5_K_M")
                        Text("Q8_0 (Maximum Quality)").tag("Q8_0")
                        Text("IQ4_XS (Efficient)").tag("IQ4_XS")
                        Text("Q2_K (Smallest)").tag("Q2_K")
                    }
                    .onChange(of: settingsManager.defaultQuantization) { _, _ in
                        settingsManager.saveSettings()
                    }

                    Toggle("Auto-load Last Model", isOn: $settingsManager.autoLoadLastModel)
                        .onChange(of: settingsManager.autoLoadLastModel) { _, _ in
                            settingsManager.saveSettings()
                        }

                    Toggle("GPU Offload", isOn: $settingsManager.enableGPUOffload)
                        .onChange(of: settingsManager.enableGPUOffload) { _, _ in
                            settingsManager.saveSettings()
                        }

                    Toggle("Apple Neural Engine", isOn: $settingsManager.enableANE)
                        .onChange(of: settingsManager.enableANE) { _, _ in
                            settingsManager.saveSettings()
                        }
                }

                // Voice
                Section("Voice") {
                    Toggle("Voice Enabled", isOn: $settingsManager.voiceEnabled)
                        .onChange(of: settingsManager.voiceEnabled) { _, newValue in
                            settingsManager.saveSettings()
                            voiceManager.setVoiceEnabled(newValue)
                        }
                    
                    NavigationLink("Voice Settings") {
                        VoiceSettingsView()
                            .environmentObject(appState)
                    }

                    Picker("Voice Language", selection: $settingsManager.voiceLanguage) {
                        Text("English (US)").tag("en-US")
                        Text("English (UK)").tag("en-GB")
                        Text("Spanish").tag("es-ES")
                        Text("French").tag("fr-FR")
                        Text("German").tag("de-DE")
                        Text("Japanese").tag("ja-JP")
                        Text("Chinese").tag("zh-CN")
                    }
                    .onChange(of: settingsManager.voiceLanguage) { _, _ in
                        settingsManager.saveSettings()
                    }

                    Toggle("Auto-send Voice Messages", isOn: $settingsManager.voiceAutoSend)
                        .onChange(of: settingsManager.voiceAutoSend) { _, _ in
                            settingsManager.saveSettings()
                        }

                    Picker("STT Engine", selection: $settingsManager.sttEngine) {
                        ForEach(STTEngine.allCases, id: \.self) { engine in
                            Text(engine.rawValue).tag(engine)
                        }
                    }
                    .onChange(of: settingsManager.sttEngine) { _, _ in
                        settingsManager.saveSettings()
                    }

                    Picker("TTS Engine", selection: $settingsManager.ttsEngine) {
                        ForEach(TTSEngine.allCases, id: \.self) { engine in
                            Text(engine.rawValue).tag(engine)
                        }
                    }
                    .onChange(of: settingsManager.ttsEngine) { _, _ in
                        settingsManager.saveSettings()
                    }

                    if !voiceManager.availableVoices.isEmpty {
                        Picker("TTS Voice", selection: $settingsManager.selectedTTSVoice) {
                            Text("Default").tag("")
                            ForEach(voiceManager.availableVoices) { voice in
                                Text("\(voice.name) (\(voice.language))").tag(voice.id)
                            }
                        }
                        .onChange(of: settingsManager.selectedTTSVoice) { _, _ in
                            settingsManager.saveSettings()
                            if let voice = voiceManager.availableVoices.first(where: { $0.id == settingsManager.selectedTTSVoice }) {
                                voiceManager.setVoice(voice)
                            }
                        }
                    }
                }

                // Network
                Section("Network") {
                    TextField("MCP Server URL", text: $settingsManager.mcpServerURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: settingsManager.mcpServerURL) { _, _ in
                            settingsManager.saveSettings()
                        }

                    SecureField("MCP Token", text: $settingsManager.mcpToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: settingsManager.mcpToken) { _, _ in
                            settingsManager.saveSettings()
                            MCPKeychain.save(token: settingsManager.mcpToken)
                        }

                    Toggle("Auto-connect MCP", isOn: $settingsManager.autoConnectMCP)
                        .onChange(of: settingsManager.autoConnectMCP) { _, _ in
                            settingsManager.saveSettings()
                        }

                    Stepper("Connection Timeout: \(Int(settingsManager.connectionTimeout))s", value: $settingsManager.connectionTimeout, in: 5...120, step: 5)
                        .onChange(of: settingsManager.connectionTimeout) { _, _ in
                            settingsManager.saveSettings()
                        }

                    Toggle("Local Network Access", isOn: $settingsManager.enableLocalNetwork)
                        .onChange(of: settingsManager.enableLocalNetwork) { _, _ in
                            settingsManager.saveSettings()
                        }
                }

                // Privacy
                Section("Privacy") {
                    Toggle("Analytics", isOn: $settingsManager.analyticsEnabled)
                        .onChange(of: settingsManager.analyticsEnabled) { _, _ in
                            settingsManager.saveSettings()
                        }
                    
                    NavigationLink("Privacy Settings") {
                        PrivacySettingsView()
                            .environmentObject(appState)
                    }

                    Toggle("Crash Reporting", isOn: $settingsManager.crashReportingEnabled)
                        .onChange(of: settingsManager.crashReportingEnabled) { _, _ in
                            settingsManager.saveSettings()
                        }

                    Stepper("Data Retention: \(settingsManager.dataRetentionDays) days", value: $settingsManager.dataRetentionDays, in: 1...365, step: 1)
                        .onChange(of: settingsManager.dataRetentionDays) { _, _ in
                            settingsManager.saveSettings()
                        }

                    Toggle("Auto-delete Old Conversations", isOn: $settingsManager.autoDeleteConversations)
                        .onChange(of: settingsManager.autoDeleteConversations) { _, _ in
                            settingsManager.saveSettings()
                        }
                }

                // Advanced
                Section("Advanced") {
                    NavigationLink("Debug Settings") {
                        DebugSettingsView()
                            .environmentObject(appState)
                    }
                    
                    NavigationLink("Accessibility") {
                        AccessibilitySettingsView()
                    }
                    
                    NavigationLink("Keyboard Shortcuts") {
                        KeyboardShortcutsSettingsView()
                            .environmentObject(appState)
                    }
                    
                    NavigationLink("Widget Settings") {
                        WidgetSettingsView()
                    }
                    
                    NavigationLink("Live Activity") {
                        LiveActivitySettingsView()
                    }
                    
                    NavigationLink("App Shortcuts") {
                        ShortcutsSettingsView()
                    }
                    
                    NavigationLink("Network") {
                        NetworkSettingsView()
                            .environmentObject(appState)
                    }
                    
                    Toggle("Developer Mode", isOn: $settingsManager.developerMode)
                        .onChange(of: settingsManager.developerMode) { _, _ in
                            settingsManager.saveSettings()
                        }

                    Toggle("Show Debug Info", isOn: $settingsManager.showDebugInfo)
                        .onChange(of: settingsManager.showDebugInfo) { _, _ in
                            settingsManager.saveSettings()
                        }

                    Picker("Log Level", selection: $settingsManager.logLevel) {
                        ForEach(LogLevel.allCases, id: \.self) { level in
                            Text(level.rawValue).tag(level)
                        }
                    }
                    .onChange(of: settingsManager.logLevel) { _, _ in
                        settingsManager.saveSettings()
                    }

                    Button("Reset to Defaults") {
                        showingResetAlert = true
                    }
                    .foregroundColor(Color.jarvisAmber)
                }

                // Data Management
                Section("Data Management") {
                    NavigationLink("Backup & Restore") {
                        BackupSettingsView()
                            .environmentObject(appState)
                    }
                    
                    NavigationLink("Export All Data") {
                        ExportAllDataView()
                    }
                    
                    NavigationLink("Import Data") {
                        ImportDataView()
                    }
                    
                    Button("Export Settings") {
                        if let data = settingsManager.exportSettings() {
                            exportData = data
                            showingExportSheet = true
                        }
                    }
                    .foregroundColor(Color.jarvisCyan)

                    Button("Import Settings") {
                        showingImportPicker = true
                    }
                    .foregroundColor(Color.jarvisCyan)

                    Button("Clear All Conversations") {
                        appState.memoryManager.clearAllMemory()
                        appState.conversations.removeAll()
                        appState.activeConversation = nil
                    }
                    .foregroundColor(Color.jarvisOffline)

                    Button("Clear Voice Cache") {
                        // Clear voice model cache
                    }
                    .foregroundColor(Color.jarvisAmber)
                }

                // About
                Section("About") {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")
                            .foregroundColor(Color.jarvisTextSecondary)
                    }

                    HStack {
                        Text("Build")
                        Spacer()
                        Text(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown")
                            .foregroundColor(Color.jarvisTextSecondary)
                    }

                    HStack {
                        Text("iOS")
                        Spacer()
                        Text(UIDevice.current.systemVersion)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }

                    HStack {
                        Text("Device")
                        Spacer()
                        Text(UIDevice.current.model)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }

                    Link("GitHub Repository", destination: URL(string: "https://github.com/jarvis-agi/jarvis-ios")!)
                        .foregroundColor(Color.jarvisCyan)

                    Link("Documentation", destination: URL(string: "https://docs.jarvis-agi.com")!)
                        .foregroundColor(Color.jarvisCyan)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showingExportSheet) {
                if let data = exportData {
                    ShareSheet(activityItems: [data])
                }
            }
            .fileImporter(
                isPresented: $showingImportPicker,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first,
                   let data = try? Data(contentsOf: url) {
                    _ = settingsManager.importSettings(data)
                }
            }
            .alert("Reset Settings", isPresented: $showingResetAlert) {
                Button("Cancel", role: .cancel) { }
                Button("Reset", role: .destructive) {
                    settingsManager.resetToDefaults()
                }
            } message: {
                Text("This will reset all settings to their default values. This action cannot be undone.")
            }
        }
    }
}

// MARK: - Share Sheet

struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Preview

#Preview {
    SettingsView()
        .environmentObject(AppState.shared)
        .environmentObject(SettingsManager.shared)
        .environmentObject(VoiceManager.shared)
        .preferredColorScheme(.dark)
}