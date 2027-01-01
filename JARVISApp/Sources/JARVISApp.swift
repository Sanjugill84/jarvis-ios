import SwiftUI
import AppIntents
import WidgetKit
import ActivityKit
import SwiftData

@main
struct JARVISApp: App {
    @StateObject private var appState = AppState.shared
    @StateObject private var toolManager = JARVISToolManager.shared
    @StateObject private var identityManager = JARVISIdentityManager.shared
    @StateObject private var permissionManager = JARVISPermissionManager.shared
    @StateObject private var syncEngine = SecureSyncEngine.shared
    @StateObject private var scheduler = JARVISBackgroundScheduler.shared
    @StateObject private var notificationManager = JARVISNotificationManager.shared
    @StateObject private var capabilityRegistry = DeviceCapabilityRegistry.shared
    @StateObject private var modelRouter = ModelCapabilityRouter.shared
    @StateObject private var intentDonator = JARVISIntentDonator.shared
    @StateObject private var voiceManager = VoiceManager.shared
    @StateObject private var memoryManager = MemoryManager.shared
    @StateObject private var modelManager = ModelManager.shared
    @StateObject private var inferenceManager = InferenceManager.shared
    @StateObject private var networkMonitor = NetworkMonitor.shared
    @StateObject private var liveActivityManager = LiveActivityManager.shared
    @StateObject private var controlCenterManager = ControlCenterManager.shared
    @StateObject private var shortcutsManager = ShortcutsManager.shared
    @StateObject private var settingsManager = SettingsManager.shared
    @StateObject private var dataManager = DataManager.shared
    @StateObject private var foundationModelsManager = FoundationModelsManager.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .environmentObject(toolManager)
                .environmentObject(identityManager)
                .environmentObject(permissionManager)
                .environmentObject(syncEngine)
                .environmentObject(scheduler)
                .environmentObject(notificationManager)
                .environmentObject(capabilityRegistry)
                .environmentObject(modelRouter)
                .environmentObject(intentDonator)
                .environmentObject(voiceManager)
                .environmentObject(memoryManager)
                .environmentObject(modelManager)
                .environmentObject(inferenceManager)
                .environmentObject(networkMonitor)
                .environmentObject(liveActivityManager)
                .environmentObject(controlCenterManager)
                .environmentObject(shortcutsManager)
                .environmentObject(settingsManager)
                .environmentObject(dataManager)
                .environmentObject(foundationModelsManager)
                .task {
                    await initializeJARVIS()
                }
                .onOpenURL { url in
                    handleOpenURL(url)
                }
        }
    }

    /// Handle GGUF files opened from Files, Share Sheet, or AirDrop.
    private func handleOpenURL(_ url: URL) {
        guard url.pathExtension.lowercased() == "gguf" else { return }
        Task { @MainActor in
            await appState.importModel(from: url)
        }
    }

    /// Initialize all JARVIS native core components on app launch.
    private func initializeJARVIS() async {
        guard !appState.isInitialized else { return }
        await appState.initialize()

        // 1. Initialize identity (device ID, session)
        await identityManager.initialize()

        // 2. Register all JARVIS tools
        await registerAllJARVISTools()

        // 3. Register default permission definitions
        await permissionManager.registerDefaultPermissions()

        // 4. Request notification authorization
        _ = await notificationManager.requestAuthorization(options: [.alert, .sound, .badge])
        await notificationManager.registerCategories()

        // 5. Check existing session and sync status
        if identityManager.sessionState.isAuthenticated {
            syncEngine.setConnected(appState.mcpConnected)
        }

        // 6. Donate app intents to Siri/Shortcuts
        await intentDonator.donateAllIntents()

        // 7. Initialize Voice Manager (WhisperKit + Kokoro)
        await voiceManager.initialize()

        // 8. Initialize FoundationModels (iOS 26+)
        if #available(iOS 26.0, *) {
            await foundationModelsManager.initialize()
        }

        // 9. Initialize Data Manager (SwiftData)
        await dataManager.initialize()

        // 10. Initialize Live Activity Manager
        await liveActivityManager.initialize()

        // 11. Initialize Control Center Manager
        await controlCenterManager.initialize()

        // 12. Initialize Shortcuts Manager
        await shortcutsManager.initialize()

        // 13. Initialize Settings Manager
        await settingsManager.initialize()

        // 14. Seed recurring work once; iOS will decide when background windows run.
        scheduler.ensureRecurringTask(.healthCheck, scheduledAt: Date().addingTimeInterval(300))
        scheduler.ensureRecurringTask(.dataPrune, scheduledAt: Date().addingTimeInterval(3600))
        scheduler.ensureRecurringTask(.modelUpdate, scheduledAt: Date().addingTimeInterval(86400))
        scheduler.scheduleBackgroundWork()

        await scheduler.processPendingTasks()
        if let token = MCPKeychain.load() {
            try? await appState.mcpClient.connectToJarvisMCP(token: token)
        }

        // 15. Update last seen
        await identityManager.updateLastSeen()
    }
}

/// Register all JARVIS tools with the tool manager
private func registerAllJARVISTools() async {
    let toolManager = JARVISToolManager.shared
    let legacyRegistry = LegacyToolRegistry.shared
    
    // Research & Intelligence
    await toolManager.register(StartResearchMissionTool.self)
    await toolManager.register(CaptureThoughtTool.self)
    
    // Device Diagnostics
    await toolManager.register(DeviceDiagnosticsTool.self)
    
    // Voice Tools
    await legacyRegistry.register(StartVoiceSessionTool())
    await legacyRegistry.register(StopVoiceSessionTool())
    
    // Model Management
    await legacyRegistry.register(LoadModelTool())
    await legacyRegistry.register(UnloadModelTool())
    await legacyRegistry.register(DownloadModelTool())
    await legacyRegistry.register(DeleteModelTool())
    
    // Memory Tools
    await legacyRegistry.register(SearchMemoryTool())
    await legacyRegistry.register(ClearMemoryTool())
    
    // MCP Tools
    await legacyRegistry.register(ConnectMCPTool())
    await legacyRegistry.register(DisconnectMCPTool())
    await legacyRegistry.register(ExecuteMCPTool())
    
    // System Tools
    await legacyRegistry.register(SystemInfoTool())
    await legacyRegistry.register(BatteryStatusTool())
    await legacyRegistry.register(NetworkStatusTool())
    
    // Settings Tools
    await legacyRegistry.register(UpdateSettingsTool())
    await legacyRegistry.register(GetSettingsTool())
}

// MARK: - Supporting Types for App Intents, Widgets, Live Activities, Controls

// These would be defined in their respective framework targets
// Included here as forward declarations for the main app

struct JARVISAppIntent: AppIntent {
    static var title: LocalizedStringResource = "JARVIS"
    static var description: IntentDescription = "Interact with JARVIS"
    
    @Parameter(title: "Query")
    var query: String
    
    func perform() async throws -> some IntentResult {
        // Implementation in AppIntents framework
        return .result()
    }
}

struct JARVISWidgetBundle: WidgetBundle {
    var body: some Widget {
        JARVISWidget()
        JARVISModelWidget()
        JARVISVoiceWidget()
    }
}

struct JARVISWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "com.sanju.jarvis.agi.widget.status", provider: JARVISWidgetTimelineProvider()) { entry in
            JARVISWidgetView(entry: entry)
        }
        .configurationDisplayName("JARVIS Status")
        .description("Shows JARVIS connection and system status")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct JARVISModelWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "com.sanju.jarvis.agi.widget.model", provider: JARVISModelWidgetTimelineProvider()) { entry in
            JARVISModelWidgetView(entry: entry)
        }
        .configurationDisplayName("JARVIS Model")
        .description("Shows active model and inference status")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct JARVISVoiceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "com.sanju.jarvis.agi.widget.voice", provider: JARVISVoiceWidgetTimelineProvider()) { entry in
            JARVISVoiceWidgetView(entry: entry)
        }
        .configurationDisplayName("JARVIS Voice")
        .description("Quick voice session controls")
        .supportedFamilies([.systemSmall])
    }
}

struct JARVISWidgetEntry: TimelineEntry {
    let date: Date
    let isConnected: Bool
    let activeModel: String
    let voiceActive: Bool
}

struct JARVISModelWidgetEntry: TimelineEntry {
    let date: Date
    let modelName: String
    let isLoading: Bool
    let tokensPerSecond: Double
}

struct JARVISVoiceWidgetEntry: TimelineEntry {
    let date: Date
    let isListening: Bool
    let sessionDuration: TimeInterval
}

struct JARVISWidgetTimelineProvider: TimelineProvider {
    typealias Entry = JARVISWidgetEntry
    
    func placeholder(in context: Context) -> JARVISWidgetEntry {
        JARVISWidgetEntry(date: Date(), isConnected: false, activeModel: "None", voiceActive: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (JARVISWidgetEntry) -> Void) {
        completion(JARVISWidgetEntry(date: Date(), isConnected: false, activeModel: "None", voiceActive: false))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<JARVISWidgetEntry>) -> Void) {
        let entry = JARVISWidgetEntry(date: Date(), isConnected: false, activeModel: "None", voiceActive: false)
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(300))))
    }
}

struct JARVISModelWidgetTimelineProvider: TimelineProvider {
    typealias Entry = JARVISModelWidgetEntry
    
    func placeholder(in context: Context) -> JARVISModelWidgetEntry {
        JARVISModelWidgetEntry(date: Date(), modelName: "None", isLoading: false, tokensPerSecond: 0)
    }

    func getSnapshot(in context: Context, completion: @escaping (JARVISModelWidgetEntry) -> Void) {
        completion(JARVISModelWidgetEntry(date: Date(), modelName: "None", isLoading: false, tokensPerSecond: 0))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<JARVISModelWidgetEntry>) -> Void) {
        let entry = JARVISModelWidgetEntry(date: Date(), modelName: "None", isLoading: false, tokensPerSecond: 0)
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(60))))
    }
}

struct JARVISVoiceWidgetTimelineProvider: TimelineProvider {
    typealias Entry = JARVISVoiceWidgetEntry
    
    func placeholder(in context: Context) -> JARVISVoiceWidgetEntry {
        JARVISVoiceWidgetEntry(date: Date(), isListening: false, sessionDuration: 0)
    }

    func getSnapshot(in context: Context, completion: @escaping (JARVISVoiceWidgetEntry) -> Void) {
        completion(JARVISVoiceWidgetEntry(date: Date(), isListening: false, sessionDuration: 0))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<JARVISVoiceWidgetEntry>) -> Void) {
        let entry = JARVISVoiceWidgetEntry(date: Date(), isListening: false, sessionDuration: 0)
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(30))))
    }
}

struct JARVISWidgetView: View {
    let entry: JARVISWidgetEntry
    
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: entry.isConnected ? "server.rack" : "server.rack.slash")
                .font(.title)
                .foregroundStyle(entry.isConnected ? .green : .red)
            Text("JARVIS")
                .font(.headline)
            Text(entry.activeModel)
                .font(.caption)
                .foregroundStyle(.secondary)
            if entry.voiceActive {
                Image(systemName: "waveform")
                    .foregroundStyle(.cyan)
                    .symbolEffect(.pulse)
            }
        }
        .padding()
    }
}

struct JARVISModelWidgetView: View {
    let entry: JARVISModelWidgetEntry
    
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "brain.head.profile")
                .font(.title)
                .foregroundStyle(entry.isLoading ? .orange : .blue)
            Text(entry.modelName)
                .font(.headline)
                .lineLimit(1)
            if entry.isLoading {
                ProgressView()
                    .scaleEffect(0.8)
            } else if entry.tokensPerSecond > 0 {
                Text("\(Int(entry.tokensPerSecond)) tok/s")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
    }
}

struct JARVISVoiceWidgetView: View {
    let entry: JARVISVoiceWidgetEntry
    
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: entry.isListening ? "waveform.circle.fill" : "waveform.circle")
                .font(.title)
                .foregroundStyle(entry.isListening ? .red : .cyan)
            if entry.isListening {
                Text("Listening...")
                    .font(.caption)
                    .foregroundStyle(.red)
            } else {
                Text("Tap to speak")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
    }
}

