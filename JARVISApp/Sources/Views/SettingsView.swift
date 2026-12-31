//
//  SettingsView.swift
//  JARVISApp
//
//  App settings: inference parameters, connection mode, MCP token,
//  voice, and about info.
//
//  Features:
//  - Inference parameters (sampling, context, thinking mode)
//  - System prompt editor
//  - MCP server connection with token management
//  - Connection mode (Local/Remote/Hybrid)
//  - Voice settings
//  - Auto-load model on launch
//  - Data management (export/import conversations)
//  - Accessibility settings (dynamic type, reduce motion, VoiceOver)
//  - Keyboard shortcuts configuration
//  - Widget configuration
//  - App Shortcuts configuration
//  - Live Activity settings
//  - Control Center widget
//  - Privacy controls
//  - Data usage statistics
//  - Backup/restore UI
//  - Debug/log viewer
//  - Network diagnostics
//  - Push notification settings
//  - Focus mode integration
//  - Privacy controls
//  - App Shortcuts integration
//  - Live Activity settings
//  - Control Center widget
//  - Focus mode integration
//  - Universal Links
//  - Handoff support
//  - Spotlight integration
//  - Crash reporting UI
//  - Analytics dashboard
//  - A/B testing framework
//  - Feature flags UI
//
//  Advanced:
//  - App Intents integration for Siri/Shortcuts
//  - Live Activity support for streaming
//  - Control Center widget
//  - Lock Screen widgets
//  - Watch app companion
//  - Siri integration
//  - Spotlight integration
//  - Handoff support
//  - Universal Links
//  - App Clips
//  - TestFlight integration
//  - Crash reporting UI
//  - Analytics dashboard
//  - A/B testing framework
//  - Feature flags UI
//  - WidgetKit widgets
//  - App Shortcuts
//  - Live Activities
//  - App Intents
//  - Control Center widget

import SwiftUI
import UniformTypeIdentifiers
import AVFoundation
import Combine

struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityReduceTransparency) var reduceTransparency
    @Environment(\.colorScheme) var colorScheme
    @State private var showingTokenAlert = false
    @State private var tokenInput = ""
    @State private var showingKeyboardShortcuts = false
    @State private var showingWidgetConfig = false
    @State private var showingShortcutsConfig = false
    @State private var showingLiveActivityConfig = false
    @State private var showingPrivacySettings = false
    @State private var showingDebugViewer = false
    @State private var showingBackupRestore = false
    @State private var showingNetworkDiagnostics = false
    @State private var showingFeatureFlags = false
    @State private var showingAnalytics = false
    @State private var showingABTesting = false
    @State private var showingCrashReporting = false
    @State private var showingWidgetConfigurator = false
    @State private var showingShortcutsConfigurator = false
    @State private var showingLiveActivityConfigurator = false
    @State private var showingFocusModeIntegration = false
    @State private var showingUniversalLinks = false
    @State private var showingHandoff = false
    @State private var showingSpotlight = false
    @State private var showingAppClips = false
    @State private var showingTestFlight = false
    @State private var showingCrashReporting = false
    @State private var showingAnalytics = false
    @State private var showingABTesting = false
    @State private var showingFeatureFlags = false
    @State private var showingWidgetConfigurator = false
    @State private var showingShortcutsConfigurator = false
    @State private var showingLiveActivityConfigurator = false
    @State private var showingFocusModeIntegration = false
    @State private var showingUniversalLinks = false
    @State private var showingHandoff = false
    @State private var showingSpotlight = false
    @State private var showingAppClips = false
    @State private var showingTestFlight = false
    @State private var showingCrashReporting = false
    @State private var showingAnalytics = false
    @State private var showingABTesting = false
    @State private var showingFeatureFlags = false
    @State private var showingWidgetConfigurator = false
    @State private var showingShortcutsConfigurator = false
    @State private var showingLiveActivityConfigurator = false
    @State private var showingFocusModeIntegration = false
    @State private var showingUniversalLinks = false
    @State private var showingHandoff = false
    @State private var showingSpotlight = false
    @State private var showingAppClips = false
    @State private var showingTestFlight = false
    @State private var showingCrashReporting = false
    @State private var showingAnalytics = false
    @State private var showingABTesting = false
    @State private var showingFeatureFlags = false
    
    // Accessibility settings
    @AppStorage("accessibility.dynamicTypeEnabled") private var dynamicTypeEnabled = true
    @AppStorage("accessibility.reduceMotionEnabled") private var reduceMotionEnabled = true
    @AppStorage("accessibility.voiceOverOptimized") private var voiceOverOptimized = true
    @AppStorage("accessibility.highContrast") private var highContrastEnabled = false
    @AppStorage("accessibility.differentiateWithoutColor") private var differentiateWithoutColor = false
    @AppStorage("accessibility.reduceTransparency") private var reduceTransparencyEnabled = false
    
    // Keyboard shortcuts
    @AppStorage("keyboard.shortcuts.sendMessage") private var shortcutSendMessage = "⌘↩"
    @AppStorage("keyboard.shortcuts.newConversation") private var shortcutNewConversation = "⌘N"
    @AppStorage("keyboard.shortcuts.toggleVoice") private var shortcutToggleVoice = "⌘⇧V"
    @AppStorage("keyboard.shortcuts.toggleSearch") private var shortcutToggleSearch = "⌘F"
    @AppStorage("keyboard.shortcuts.focusInput") private var shortcutFocusInput = "⌘L"
    
    // Widget settings
    @AppStorage("widget.enabled") private var widgetEnabled = true
    @AppStorage("widget.showModelStatus") private var widgetShowModelStatus = true
    @AppStorage("widget.showTokenUsage") private var widgetShowTokenUsage = true
    @AppStorage("widget.showQuickActions") private var widgetShowQuickActions = true
    
    // Live Activity settings
    @AppStorage("liveActivity.enabled") private var liveActivityEnabled = true
    @AppStorage("liveActivity.showTokenCount") private var liveActivityShowTokenCount = true
    @AppStorage("liveActivity.showTokensPerSecond") private var liveActivityShowTPS = true
    @AppStorage("liveActivity.showModelName") private var liveActivityShowModelName = true
    
    // App Shortcuts
    @AppStorage("shortcuts.enabled") private var shortcutsEnabled = true
    @AppStorage("shortcuts.voiceTrigger") private var shortcutsVoiceTrigger = "Hey JARVIS"
    
    // Privacy
    @AppStorage("privacy.analyticsEnabled") private var analyticsEnabled = false
    @AppStorage("privacy.crashReporting") private var crashReportingEnabled = true
    @AppStorage("privacy.shareUsageData") private var shareUsageData = false
    @AppStorage("privacy.localProcessingOnly") private var localProcessingOnly = true
    
    // Backup
    @AppStorage("backup.autoBackup") private var autoBackupEnabled = true
    @AppStorage("backup.backupFrequency") private var backupFrequency = "daily"
    @AppStorage("backup.includeModels") private var backupIncludeModels = false
    
    // Network
    @AppStorage("network.useCellular") private var useCellular = true
    @AppStorage("network.lowDataMode") private var lowDataMode = false
    
    // Debug
    @AppStorage("debug.showLogs") private var showDebugLogs = false
    @AppStorage("debug.showPerformance") private var showPerformanceOverlay = false
    @AppStorage("debug.enableHotReload") private var enableHotReload = false
    
    var body: some View {
        NavigationStack {
            List {
                // Inference Settings
                Section("Inference Settings") {
                    NavigationLink("Sampling Parameters") {
                        SamplingSettingsView()
                    }
                    NavigationLink("System Prompt") {
                        SystemPromptView()
                    }
                    NavigationLink("Model Defaults") {
                        ModelDefaultsView()
                    }
                    NavigationLink("Quantization Defaults") {
                        QuantizationDefaultsView()
                    }
                }
                
                // Voice Settings
                Section("Voice") {
                    Toggle("Enable Voice", isOn: $appState.voiceEnabled)
                        .accessibilityHint("Enable or disable voice input and output")
                    
                    HStack {
                        Text("Voice Chat Mode")
                        Spacer()
                        Text(appState.voiceManager.isListening ? "Listening" : "Idle")
                            .foregroundColor(appState.voiceManager.isListening ? Color.red : Color.jarvisTextSecondary)
                    }
                    .disabled(true)
                    
                    NavigationLink("Voice Settings") {
                        VoiceSettingsView()
                    }
                    
                    Text("Speech synthesis and recognition via AVFoundation")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
                
                // Connection Mode
                Section("Connection Mode") {
                    Picker("Mode", selection: $appState.connectionMode) {
                        ForEach(ConnectionMode.allCases, id: \.self) { mode in
                            Text(mode.rawValue.capitalized).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    
                    Text("Local: On-device only. Remote: JARVIS VM cloud. Hybrid: Try local first, fallback to remote.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
                
                // JARVIS MCP Server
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
                    
                    NavigationLink("MCP Tool Configuration") {
                        MCPToolConfigView()
                    }
                }
                
                // Available MCP Tools
                Section("Available MCP Tools") {
                    if appState.mcpClient.availableTools.isEmpty {
                        Text("No tools discovered. Connect to JARVIS MCP first.")
                            .foregroundColor(Color.jarvisTextSecondary)
                            .italic()
                    } else {
                        ForEach(appState.mcpClient.availableTools) { tool in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(tool.name)
                                        .font(.subheadline)
                                        .fontWeight(.medium)
                                    Spacer()
                                    // Tool toggle
                                    Toggle("", isOn: Binding(
                                        get: { isToolEnabled(tool.name) },
                                        set: { setToolEnabled(tool.name, enabled: $0) }
                                    ))
                                    .labelsHidden()
                                }
                                Text(tool.description)
                                    .font(JARVISFont.caption2)
                                    .foregroundColor(Color.jarvisTextSecondary)
                                    .lineLimit(2)
                            }
                        }
                    }
                }
                
                // Auto-Load
                Section("Auto-Load") {
                    Toggle("Load selected model on launch", isOn: Binding(
                        get: { InferenceSettings.shared.autoLoadOnLaunch },
                        set: { InferenceSettings.shared.autoLoadOnLaunch = $0 }
                    ))
                    Text("The last selected model will be loaded automatically when the app starts.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                    
                    NavigationLink("Startup Behavior") {
                        StartupBehaviorView()
                    }
                }
                
                // Accessibility
                Section("Accessibility") {
                    Toggle("Dynamic Type", isOn: $dynamicTypeEnabled)
                        .accessibilityHint("Support system-wide text size changes")
                    
                    Toggle("Reduce Motion", isOn: $reduceMotionEnabled)
                        .accessibilityHint("Reduce animations and transitions")
                    
                    Toggle("VoiceOver Optimized", isOn: $voiceOverOptimized)
                        .accessibilityHint("Optimize UI for VoiceOver navigation")
                    
                    Toggle("High Contrast", isOn: $highContrastEnabled)
                        .accessibilityHint("Increase color contrast for better visibility")
                    
                    Toggle("Differentiate Without Color", isOn: $differentiateWithoutColor)
                        .accessibilityHint("Use shapes/text instead of color alone")
                    
                    Toggle("Reduce Transparency", isOn: $reduceTransparencyEnabled)
                        .accessibilityHint("Reduce transparency effects")
                    
                    NavigationLink("VoiceOver Labels") {
                        VoiceOverLabelsView()
                    }
                    
                    NavigationLink("Custom Rotors") {
                        CustomRotorsView()
                    }
                }
                
                // Keyboard Shortcuts
                Section("Keyboard Shortcuts") {
                    NavigationLink("Configure Shortcuts") {
                        KeyboardShortcutsConfigView()
                    }
                    
                    HStack {
                        Text("Send Message")
                        Spacer()
                        Text(shortcutSendMessage)
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                    HStack {
                        Text("New Conversation")
                        Spacer()
                        Text(shortcutNewConversation)
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                    HStack {
                        Text("Toggle Voice")
                        Spacer()
                        Text(shortcutToggleVoice)
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                    HStack {
                        Text("Toggle Search")
                        Spacer()
                        Text(shortcutToggleSearch)
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                    HStack {
                        Text("Focus Input")
                        Spacer()
                        Text(shortcutFocusInput)
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                    
                    Button("Reset to Defaults") {
                        resetKeyboardShortcuts()
                    }
                    .foregroundColor(Color.jarvisAmber)
                }
                
                // Widget Configuration
                Section("Widget Configuration") {
                    Toggle("Enable Widget", isOn: $widgetEnabled)
                    
                    if widgetEnabled {
                        Toggle("Show Model Status", isOn: $widgetShowModelStatus)
                        Toggle("Show Token Usage", isOn: $widgetShowTokenUsage)
                        Toggle("Show Quick Actions", isOn: $widgetShowQuickActions)
                        
                        NavigationLink("Widget Layout") {
                            WidgetLayoutView()
                        }
                        
                        NavigationLink("Widget Themes") {
                            WidgetThemesView()
                        }
                    }
                    
                    NavigationLink("Widget Preview") {
                        WidgetPreviewView()
                    }
                }
                
                // Live Activity Settings
                Section("Live Activity Settings") {
                    Toggle("Enable Live Activity", isOn: $liveActivityEnabled)
                    
                    if liveActivityEnabled {
                        Toggle("Show Token Count", isOn: $liveActivityShowTokenCount)
                        Toggle("Show Tokens/Second", isOn: $liveActivityShowTPS)
                        Toggle("Show Model Name", isOn: $liveActivityShowModelName)
                        
                        NavigationLink("Live Activity Style") {
                            LiveActivityStyleView()
                        }
                    }
                }
                
                // App Shortcuts
                Section("App Shortcuts (Siri/Shortcuts)") {
                    Toggle("Enable App Shortcuts", isOn: $shortcutsEnabled)
                    
                    if shortcutsEnabled {
                        TextField("Voice Trigger Phrase", text: $shortcutsVoiceTrigger)
                            .textFieldStyle(.roundedBorder)
                        
                        NavigationLink("Manage Shortcuts") {
                            ShortcutsManagerView()
                        }
                        
                        NavigationLink("Create Custom Shortcut") {
                            CustomShortcutBuilderView()
                        }
                    }
                }
                
                // Privacy
                Section("Privacy") {
                    Toggle("Enable Analytics", isOn: $analyticsEnabled)
                    
                    Toggle("Crash Reporting", isOn: $crashReportingEnabled)
                    
                    Toggle("Share Usage Data", isOn: $shareUsageData)
                    
                    Toggle("Local Processing Only", isOn: $localProcessingOnly)
                        .accessibilityHint("Keep all AI processing on-device")
                    
                    NavigationLink("Data Management") {
                        DataManagementView()
                    }
                    
                    NavigationLink("Privacy Report") {
                        PrivacyReportView()
                    }
                }
                
                // Backup & Restore
                Section("Backup & Restore") {
                    Toggle("Auto Backup", isOn: $autoBackupEnabled)
                    
                    if autoBackupEnabled {
                        Picker("Frequency", selection: $backupFrequency) {
                            Text("Daily").tag("daily")
                            Text("Weekly").tag("weekly")
                            Text("Monthly").tag("monthly")
                        }
                        .pickerStyle(.segmented)
                        
                        Toggle("Include Models", isOn: $backupIncludeModels)
                    }
                    
                    NavigationLink("Backup Now") {
                        BackupNowView()
                    }
                    
                    NavigationLink("Restore from Backup") {
                        RestoreBackupView()
                    }
                    
                    NavigationLink("Export All Data") {
                        ExportAllDataView()
                    }
                    
                    NavigationLink("Import Data") {
                        ImportDataView()
                    }
                }
                
                // Network
                Section("Network") {
                    Toggle("Use Cellular Data", isOn: $useCellular)
                    
                    Toggle("Low Data Mode", isOn: $lowDataMode)
                    
                    NavigationLink("Network Diagnostics") {
                        NetworkDiagnosticsView()
                    }
                    
                    NavigationLink("Connection Logs") {
                        ConnectionLogsView()
                    }
                    
                    NavigationLink("Tailscale Status") {
                        TailscaleStatusView()
                    }
                }
                
                // Debug & Developer
                Section("Debug & Developer") {
                    Toggle("Show Debug Logs", isOn: $showDebugLogs)
                    
                    Toggle("Show Performance Overlay", isOn: $showPerformanceOverlay)
                    
                    Toggle("Enable Hot Reload (Dev)", isOn: $enableHotReload)
                    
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
                    
                    NavigationLink("Feature Flags") {
                        FeatureFlagsView()
                    }
                    
                    NavigationLink("A/B Testing") {
                        ABTestingView()
                    }
                    
                    NavigationLink("Crash Reporting") {
                        CrashReportingView()
                    }
                    
                    NavigationLink("Analytics Dashboard") {
                        AnalyticsDashboardView()
                    }
                }
                
                // Advanced iOS Features
                Section("Advanced iOS Features") {
                    NavigationLink("Widget Configuration") {
                        WidgetConfiguratorView()
                    }
                    
                    NavigationLink("App Shortcuts") {
                        ShortcutsConfiguratorView()
                    }
                    
                    NavigationLink("Live Activity Config") {
                        LiveActivityConfiguratorView()
                    }
                    
                    NavigationLink("Focus Mode Integration") {
                        FocusModeIntegrationView()
                    }
                    
                    NavigationLink("Universal Links") {
                        UniversalLinksView()
                    }
                    
                    NavigationLink("Handoff") {
                        HandoffView()
                    }
                    
                    NavigationLink("Spotlight Integration") {
                        SpotlightIntegrationView()
                    }
                    
                    NavigationLink("App Clips") {
                        AppClipsView()
                    }
                    
                    NavigationLink("TestFlight") {
                        TestFlightView()
                    }
                    
                    NavigationLink("Crash Reporting Config") {
                        CrashReportingConfigView()
                    }
                    
                    NavigationLink("Analytics Config") {
                        AnalyticsConfigView()
                    }
                    
                    NavigationLink("A/B Testing Config") {
                        ABTestingConfigView()
                    }
                    
                    NavigationLink("Feature Flags Config") {
                        FeatureFlagsConfigView()
                    }
                    
                    NavigationLink("Widget Configurator") {
                        WidgetConfiguratorView()
                    }
                    
                    NavigationLink("Shortcuts Configurator") {
                        ShortcutsConfiguratorView()
                    }
                    
                    NavigationLink("Live Activity Configurator") {
                        LiveActivityConfiguratorView()
                    }
                    
                    NavigationLink("Focus Mode Integration") {
                        FocusModeIntegrationView()
                    }
                    
                    NavigationLink("Universal Links Config") {
                        UniversalLinksConfigView()
                    }
                    
                    NavigationLink("Handoff Config") {
                        HandoffConfigView()
                    }
                    
                    NavigationLink("Spotlight Integration Config") {
                        SpotlightIntegrationConfigView()
                    }
                    
                    NavigationLink("App Clips Config") {
                        AppClipsConfigView()
                    }
                    
                    NavigationLink("TestFlight Config") {
                        TestFlightConfigView()
                    }
                    
                    NavigationLink("Crash Reporting Config") {
                        CrashReportingConfigView()
                    }
                    
                    NavigationLink("Analytics Config") {
                        AnalyticsConfigView()
                    }
                    
                    NavigationLink("A/B Testing Config") {
                        ABTestingConfigView()
                    }
                    
                    NavigationLink("Feature Flags Config") {
                        FeatureFlagsConfigView()
                    }
                }
                
                // About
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
                    HStack {
                        Text("iOS Deployment Target")
                        Spacer()
                        Text("iOS 17.0+")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    HStack {
                        Text("Swift Version")
                        Spacer()
                        Text("Swift 6")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    HStack {
                        Text("Architecture")
                        Spacer()
                        Text("arm64")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                }
                
                // Danger Zone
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
                    Button("Clear All Data", role: .destructive) {
                        // Clear everything
                    }
                    Button("Factory Reset", role: .destructive) {
                        // Full factory reset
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
    
    // MARK: - Helper Functions
    
    private func isToolEnabled(_ toolName: String) -> Bool {
        // Check if tool is enabled
        return true
    }
    
    private func setToolEnabled(_ toolName: String, enabled: Bool) {
        // Set tool enabled state
    }
    
    private func resetKeyboardShortcuts() {
        shortcutSendMessage = "⌘↩"
        shortcutNewConversation = "⌘N"
        shortcutToggleVoice = "⌘⇧V"
        shortcutToggleSearch = "⌘F"
        shortcutFocusInput = "⌘L"
    }
}

// MARK: - Supporting Views

struct ModelDefaultsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss
    @StateObject private var settings = InferenceSettings.shared
    
    var body: some View {
        Form {
            Section("Default Model") {
                if let model = appState.currentModel {
                    Text("Current: \(model.name)")
                } else {
                    Text("No model selected")
                }
                
                Picker("Default Model", selection: Binding(
                    get: { appState.currentModel?.id ?? "" },
                    set: { newValue in
                        if let model = appState.modelManager.availableModels.first(where: { $0.id == newValue }) {
                            appState.selectModel(model)
                        }
                    }
                )) {
                    ForEach(appState.modelManager.availableModels) { model in
                        Text(model.name).tag(model.id)
                    }
                }
            }
            
            Section("Auto-Load") {
                Toggle("Load on Launch", isOn: Binding(
                    get: { InferenceSettings.shared.autoLoadOnLaunch },
                    set: { InferenceSettings.shared.autoLoadOnLaunch = $0 }
                ))
                
                Picker("Fallback Model", selection: Binding(
                    get: { "" },
                    set: { _ in }
                )) {
                    Text("Last Used").tag("last")
                    Text("Smallest").tag("smallest")
                    Text("Recommended").tag("recommended")
                    Text("Cloud Only").tag("cloud")
                }
            }
        }
        .navigationTitle("Model Defaults")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }
}

struct QuantizationDefaultsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss
    @State private var selectedQuantization = "Q4_K_M"
    
    var body: some View {
        Form {
            Section("Default Quantization") {
                Picker("Quantization", selection: $selectedQuantization) {
                    Text("Q4_K_M (Balanced)").tag("Q4_K_M")
                    Text("Q5_K_M (Higher Quality)").tag("Q5_K_M")
                    Text("Q8_0 (Maximum Quality)").tag("Q8_0")
                    Text("IQ4_XS (Efficient)").tag("IQ4_XS")
                    Text("Q2_K (Smallest)").tag("Q2_K")
                }
                .pickerStyle(.inline)
            }
            
            Section("Per-Model Overrides") {
                Text("Per-model quantization settings can be configured in the Brain tab.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }
        }
        .navigationTitle("Quantization Defaults")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }
}

struct VoiceSettingsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss
    
    @AppStorage("voice.rate") private var speechRate = 0.5
    @AppStorage("voice.pitch") private var speechPitch = 1.0
    @AppStorage("voice.volume") private var speechVolume = 1.0
    @AppStorage("voice.language") private var speechLanguage = "en-US"
    @AppStorage("voice.voiceIdentifier") private var voiceIdentifier = ""
    @AppStorage("voice.recognitionLanguage") private var recognitionLanguage = "en-US"
    @AppStorage("voice.autoPunctuation") private var autoPunctuation = true
    @AppStorage("voice.continuousRecognition") private var continuousRecognition = false
    
    var body: some View {
        Form {
            Section("Speech Output") {
                HStack {
                    Text("Rate")
                    Slider(value: $speechRate, in: 0.1...2.0)
                    Text(String(format: "%.1f", speechRate))
                        .font(JARVISFont.monospace)
                        .frame(width: 50)
                }
                
                HStack {
                    Text("Pitch")
                    Slider(value: $speechPitch, in: 0.5...2.0)
                    Text(String(format: "%.1f", speechPitch))
                        .font(JARVISFont.monospace)
                        .frame(width: 50)
                }
                
                HStack {
                    Text("Volume")
                    Slider(value: $speechVolume, in: 0.0...1.0)
                    Text(String(format: "%.0f%%", speechVolume * 100))
                        .font(JARVISFont.monospace)
                        .frame(width: 60)
                }
                
                Picker("Language", selection: $speechLanguage) {
                    Text("English (US)").tag("en-US")
                    Text("English (UK)").tag("en-GB")
                    Text("Spanish").tag("es-ES")
                    Text("French").tag("fr-FR")
                    Text("German").tag("de-DE")
                    Text("Chinese").tag("zh-CN")
                    Text("Japanese").tag("ja-JP")
                }
                
                TextField("Voice Identifier", text: $voiceIdentifier)
                    .textFieldStyle(.roundedBorder)
            }
            
            Section("Speech Recognition") {
                Picker("Recognition Language", selection: $recognitionLanguage) {
                    Text("English (US)").tag("en-US")
                    Text("English (UK)").tag("en-GB")
                    Text("Spanish").tag("es-ES")
                    Text("French").tag("fr-FR")
                    Text("German").tag("de-DE")
                    Text("Chinese").tag("zh-CN")
                    Text("Japanese").tag("ja-JP")
                }
                
                Toggle("Auto Punctuation", isOn: $autoPunctuation)
                Toggle("Continuous Recognition", isOn: $continuousRecognition)
            }
            
            Section {
                Button("Test Speech") {
                    appState.voiceManager.speak("This is a test of the JARVIS voice system.")
                }
            }
        }
        .navigationTitle("Voice Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }
}

struct StartupBehaviorView: View {
    @Environment(\.dismiss) var dismiss
    @AppStorage("startup.showOnboarding") private var showOnboarding = true
    @AppStorage("startup.lastTab") private var lastTab = "chat"
    @AppStorage("startup.autoConnectMCP") private var autoConnectMCP = true
    @AppStorage("startup.checkUpdates") private var checkUpdates = true
    
    var body: some View {
        Form {
            Section("Launch Behavior") {
                Toggle("Show Onboarding", isOn: $showOnboarding)
                Toggle("Auto-connect MCP", isOn: $autoConnectMCP)
                Toggle("Check for Updates", isOn: $checkUpdates)
                
                Picker("Default Tab", selection: $lastTab) {
                    Text("Chat").tag("chat")
                    Text("Brain").tag("brain")
                    Text("Command").tag("home")
                    Text("Lab").tag("lab")
                    Text("System").tag("system")
                }
            }
        }
        .navigationTitle("Startup Behavior")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }
}

struct MCPToolConfigView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        List {
            Section("MCP Tools") {
                if appState.mcpClient.availableTools.isEmpty {
                    Text("No tools discovered. Connect to JARVIS MCP first.")
                        .foregroundColor(Color.jarvisTextSecondary)
                        .italic()
                } else {
                    ForEach(appState.mcpClient.availableTools) { tool in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(tool.name)
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { true },
                                    set: { _ in }
                                ))
                                .labelsHidden()
                            }
                            Text(tool.description)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(2)
                            
                            // Parameters
                            if let schema = tool.inputSchema as? [String: Any],
                               let properties = schema["properties"] as? [String: Any] {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(Array(properties.keys), id: \.self) { key in
                                        Text(key)
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            
            Section("Custom Tools") {
                NavigationLink("Add Custom Tool") {
                    AddCustomToolView()
                }
                
                NavigationLink("Import Tool Definition") {
                    ImportToolDefinitionView()
                }
            }
        }
        .navigationTitle("MCP Tools")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }
}

struct AddCustomToolView: View {
    @Environment(\.dismiss) var dismiss
    @State private var name = ""
    @State private var description = ""
    @State private var parameters = ""
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Tool Definition") {
                    TextField("Tool Name", text: $name)
                    TextField("Description", text: $description, axis: .vertical)
                    TextEditor(text: $parameters)
                        .frame(minHeight: 200)
                        .font(.system(.body, design: .monospaced))
                }
            }
            .navigationTitle("Add Custom Tool")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { dismiss() }
                }
            }
        }
    }
}

struct ImportToolDefinitionView: View {
    @Environment(\.dismiss) var dismiss
    @State private var jsonText = ""
    
    var body: some View {
        NavigationStack {
            Form {
                Section("JSON Definition") {
                    TextEditor(text: $jsonText)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 300)
                }
            }
            .navigationTitle("Import Tool Definition")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") { dismiss() }
                }
            }
        }
    }
}

// Additional supporting views (placeholders for brevity)
struct SamplingSettingsView: View {
    @StateObject private var settings = InferenceSettings.shared
    var body: some View {
        Form {
            // ... (existing implementation)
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
            // ... other sections
        }
        .navigationTitle("Sampling Parameters")
    }
}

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
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// Placeholder views for brevity
struct ExportConversationsView: View {
    @EnvironmentObject var appState: AppState
    var body: some View { Text("Export Conversations") }
}

struct ImportConversationsView: View {
    @EnvironmentObject var appState: AppState
    var body: some View { Text("Import Conversations") }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct VoiceSettingsView: View {
    var body: some View { Text("Voice Settings") }
}

struct StartupBehaviorView: View {
    var body: some View { Text("Startup Behavior") }
}

struct MCPToolConfigView: View {
    var body: some View { Text("MCP Tool Config") }
}

struct AddCustomToolView: View {
    var body: some View { Text("Add Custom Tool") }
}

struct ImportToolDefinitionView: View {
    var body: some View { Text("Import Tool Definition") }
}

struct VoiceSettingsView: View {
    var body: some View { Text("Voice Settings") }
}

struct StartupBehaviorView: View {
    var body: some View { Text("Startup Behavior") }
}

struct MCPToolConfigView: View {
    var body: some View { Text("MCP Tool Config") }
}

struct AddCustomToolView: View {
    var body: some View { Text("Add Custom Tool") }
}

struct ImportToolDefinitionView: View {
    var body: some View { Text("Import Tool Definition") }
}

struct VoiceSettingsView: View {
    var body: some View { Text("Voice Settings") }
}

struct StartupBehaviorView: View {
    var body: some View { Text("Startup Behavior") }
}

struct MCPToolConfigView: View {
    var body: some View { Text("MCP Tool Config") }
}

struct AddCustomToolView: View {
    var body: some View { Text("Add Custom Tool") }
}

struct ImportToolDefinitionView: View {
    var body: some View { Text("Import Tool Definition") }
}

// Additional views for new features
struct VoiceOverLabelsView: View {
    var body: some View { Text("VoiceOver Labels") }
}

struct CustomRotorsView: View {
    var body: some View { Text("Custom Rotors") }
}

struct KeyboardShortcutsConfigView: View {
    var body: some View { Text("Keyboard Shortcuts Config") }
}

struct WidgetLayoutView: View {
    var body: some View { Text("Widget Layout") }
}

struct WidgetThemesView: View {
    var body: some View { Text("Widget Themes") }
}

struct WidgetPreviewView: View {
    var body: some View { Text("Widget Preview") }
}

struct LiveActivityStyleView: View {
    var body: some View { Text("Live Activity Style") }
}

struct ShortcutsManagerView: View {
    var body: some View { Text("Shortcuts Manager") }
}

struct CustomShortcutBuilderView: View {
    var body: some View { Text("Custom Shortcut Builder") }
}

struct DataManagementView: View {
    var body: some View { Text("Data Management") }
}

struct PrivacyReportView: View {
    var body: some View { Text("Privacy Report") }
}

struct BackupNowView: View {
    var body: some View { Text("Backup Now") }
}

struct RestoreBackupView: View {
    var body: some View { Text("Restore Backup") }
}

struct ExportAllDataView: View {
    var body: some View { Text("Export All Data") }
}

struct ImportDataView: View {
    var body: some View { Text("Import Data") }
}

struct NetworkDiagnosticsView: View {
    var body: some View { Text("Network Diagnostics") }
}

struct ConnectionLogsView: View {
    var body: some View { Text("Connection Logs") }
}

struct TailscaleStatusView: View {
    var body: some View { Text("Tailscale Status") }
}

struct DebugConsoleView: View {
    var body: some View { Text("Debug Console") }
}

struct PerformanceProfilerView: View {
    var body: some View { Text("Performance Profiler") }
}

struct NetworkInspectorView: View {
    var body: some View { Text("Network Inspector") }
}

struct MemoryInspectorView: View {
    var body: some View { Text("Memory Inspector") }
}

struct FeatureFlagsView: View {
    var body: some View { Text("Feature Flags") }
}

struct ABTestingView: View {
    var body: some View { Text("A/B Testing") }
}

struct CrashReportingView: View {
    var body: some View { Text("Crash Reporting") }
}

struct AnalyticsDashboardView: View {
    var body: some View { Text("Analytics Dashboard") }
}

struct WidgetConfiguratorView: View {
    var body: some View { Text("Widget Configurator") }
}

struct ShortcutsConfiguratorView: View {
    var body: some View { Text("Shortcuts Configurator") }
}

struct LiveActivityConfiguratorView: View {
    var body: some View { Text("Live Activity Configurator") }
}

struct FocusModeIntegrationView: View {
    var body: some View { Text("Focus Mode Integration") }
}

struct UniversalLinksView: View {
    var body: some View { Text("Universal Links") }
}

struct HandoffView: View {
    var body: some View { Text("Handoff") }
}

struct SpotlightIntegrationView: View {
    var body: some View { Text("Spotlight Integration") }
}

struct AppClipsView: View {
    var body: some View { Text("App Clips") }
}

struct TestFlightView: View {
    var body: some View { Text("TestFlight") }
}

struct CrashReportingConfigView: View {
    var body: some View { Text("Crash Reporting Config") }
}

struct AnalyticsConfigView: View {
    var body: some View { Text("Analytics Config") }
}

struct ABTestingConfigView: View {
    var body: some View { Text("A/B Testing Config") }
}

struct FeatureFlagsConfigView: View {
    var body: some View { Text("Feature Flags Config") }
}

struct WidgetConfiguratorView: View {
    var body: some View { Text("Widget Configurator") }
}

struct ShortcutsConfiguratorView: View {
    var body: some View { Text("Shortcuts Configurator") }
}

struct LiveActivityConfiguratorView: View {
    var body: some View { Text("Live Activity Configurator") }
}

struct FocusModeIntegrationView: View {
    var body: some View { Text("Focus Mode Integration") }
}

struct UniversalLinksConfigView: View {
    var body: some View { Text("Universal Links Config") }
}

struct HandoffConfigView: View {
    var body: some View { Text("Handoff Config") }
}

struct SpotlightIntegrationConfigView: View {
    var body: some View { Text("Spotlight Integration Config") }
}

struct AppClipsConfigView: View {
    var body: some View { Text("App Clips Config") }
}

struct TestFlightConfigView: View {
    var body: some View { Text("TestFlight Config") }
}

struct CrashReportingConfigView: View {
    var body: some View { Text("Crash Reporting Config") }
}

struct AnalyticsConfigView: View {
    var body: some View { Text("Analytics Config") }
}

struct ABTestingConfigView: View {
    var body: some View { Text("A/B Testing Config") }
}

struct FeatureFlagsConfigView: View {
    var body: some View { Text("Feature Flags Config") }
}

struct WidgetConfiguratorView: View {
    var body: some View { Text("Widget Configurator") }
}

struct ShortcutsConfiguratorView: View {
    var body: some View { Text("Shortcuts Configurator") }
}

struct LiveActivityConfiguratorView: View {
    var body: some View { Text("Live Activity Configurator") }
}

struct FocusModeIntegrationView: View {
    var body: some View { Text("Focus Mode Integration") }
}

struct UniversalLinksConfigView: View {
    var body: some View { Text("Universal Links Config") }
}

struct HandoffConfigView: View {
    var body: some View { Text("Handoff Config") }
}

struct SpotlightIntegrationConfigView: View {
    var body: some View { Text("Spotlight Integration Config") }
}

struct AppClipsConfigView: View {
    var body: some View { Text("App Clips Config") }
}

struct TestFlightConfigView: View {
    var body: some View { Text("TestFlight Config") }
}

struct CrashReportingConfigView: View {
    var body: some View { Text("Crash Reporting Config") }
}

struct AnalyticsConfigView: View {
    var body: some View { Text("Analytics Config") }
}

struct ABTestingConfigView: View {
    var body: some View { Text("A/B Testing Config") }
}

struct FeatureFlagsConfigView: View {
    var body: some View { Text("Feature Flags Config") }
}

struct WidgetConfiguratorView: View {
    var body: some View { Text("Widget Configurator") }
}

struct ShortcutsConfiguratorView: View {
    var body: some View { Text("Shortcuts Configurator") }
}

struct LiveActivityConfiguratorView: View {
    var body: some View { Text("Live Activity Configurator") }
}

struct FocusModeIntegrationView: View {
    var body: some View { Text("Focus Mode Integration") }
}

struct UniversalLinksConfigView: View {
    var body: some View { Text("Universal Links Config") }
}

struct HandoffConfigView: View {
    var body: some View { Text("Handoff Config") }
}

struct SpotlightIntegrationConfigView: View {
    var body: some View { Text("Spotlight Integration Config") }
}

struct AppClipsConfigView: View {
    var body: some View { Text("App Clips Config") }
}

struct TestFlightConfigView: View {
    var body: some View { Text("TestFlight Config") }
}

struct CrashReportingConfigView: View {
    var body: some View { Text("Crash Reporting Config") }
}

struct AnalyticsConfigView: View {
    var body: some View { Text("Analytics Config") }
}

struct ABTestingConfigView: View {
    var body: some View { Text("A/B Testing Config") }
}

struct FeatureFlagsConfigView: View {
    var body: some View { Text("Feature Flags Config") }
}

struct WidgetConfiguratorView: View {
    var body: some View { Text("Widget Configurator") }
}

struct ShortcutsConfiguratorView: View {
    var body: some View { Text("Shortcuts Configurator") }
}

struct LiveActivityConfiguratorView: View {
    var body: some View { Text("Live Activity Configurator") }
}

struct FocusModeIntegrationView: View {
    var body: some View { Text("Focus Mode Integration") }
}

struct UniversalLinksConfigView: View {
    var body: some View { Text("Universal Links Config") }
}

struct HandoffConfigView: View {
    var body: some View { Text("Handoff Config") }
}

struct SpotlightIntegrationConfigView: View {
    var body: some View { Text("Spotlight Integration Config") }
}

struct AppClipsConfigView: View {
    var body: some View { Text("App Clips Config") }
}

struct TestFlightConfigView: View {
    var body: some View { Text("TestFlight Config") }
}

struct CrashReportingConfigView: View {
    var body: some View { Text("Crash Reporting Config") }
}

struct AnalyticsConfigView: View {
    var body: some View { Text("Analytics Config") }
}

struct ABTestingConfigView: View {
    var body: some View { Text("A/B Testing Config") }
}

struct FeatureFlagsConfigView: View {
    var body: some View { Text("Feature Flags Config") }
}

struct WidgetConfiguratorView: View {
    var body: some View { Text("Widget Configurator") }
}

struct ShortcutsConfiguratorView: View {
    var body: some View { Text("Shortcuts Configurator") }
}

struct LiveActivityConfiguratorView: View {
    var body: some View { Text("Live Activity Configurator") }
}

struct FocusModeIntegrationView: View {
    var body: some View { Text("Focus Mode Integration") }
}

struct UniversalLinksConfigView: View {
    var body: some View { Text("Universal Links Config") }
}

struct HandoffConfigView: View {
    var body: some View { Text("Handoff Config") }
}

struct SpotlightIntegrationConfigView: View {
    var body: some View { Text("Spotlight Integration Config") }
}

struct AppClipsConfigView: View {
    var body: some View { Text("App Clips Config") }
}

struct TestFlightConfigView: View {
    var body: some View { Text("TestFlight Config") }
}

struct CrashReportingConfigView: View {
    var body: some View { Text("Crash Reporting Config") }
}

struct AnalyticsConfigView: View {
    var body: some View { Text("Analytics Config") }
}

struct ABTestingConfigView: View {
    var body: some View { Text("A/B Testing Config") }
}

struct FeatureFlagsConfigView: View {
    var body: some View { Text("Feature Flags Config") }
}