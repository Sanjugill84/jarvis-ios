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
                .onAppear {
                    initializeJARVIS()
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
    private func initializeJARVIS() {
        guard !appState.isInitialized else { return }
        appState.initialize()

        // 1. Initialize identity (device ID, session)
        identityManager.initialize()

        // 2. Register all JARVIS tools
        registerAllJARVISTools()

        // 3. Register default permission definitions
        permissionManager.registerDefaultPermissions() // Already done in init, but ensure

        // 4. Request notification authorization
        Task {
            _ = await notificationManager.requestAuthorization(options: [.alert, .sound, .badge])
            notificationManager.registerCategories()
        }

        // 5. Check existing session and sync status
        if identityManager.sessionState.isAuthenticated {
            syncEngine.setConnected(appState.mcpConnected)
        }

        // 6. Donate app intents to Siri/Shortcuts
        intentDonator.donateAllIntents()

        // 7. Initialize Voice Manager (WhisperKit + Kokoro)
        Task {
            await voiceManager.initialize()
        }

        // 8. Initialize FoundationModels (iOS 26+)
        if #available(iOS 26.0, *) {
            Task {
                await foundationModelsManager.initialize()
            }
        }

        // 9. Initialize Data Manager (SwiftData)
        Task {
            await dataManager.initialize()
        }

        // 10. Initialize Live Activity Manager
        liveActivityManager.initialize()

        // 11. Initialize Control Center Manager
        controlCenterManager.initialize()

        // 12. Initialize Shortcuts Manager
        shortcutsManager.initialize()

        // 13. Initialize Settings Manager
        settingsManager.initialize()

        // 14. Seed recurring work once; iOS will decide when background windows run.
        scheduler.ensureRecurringTask(.healthCheck, scheduledAt: Date().addingTimeInterval(300))
        scheduler.ensureRecurringTask(.dataPrune, scheduledAt: Date().addingTimeInterval(3600))
        scheduler.ensureRecurringTask(.modelUpdate, scheduledAt: Date().addingTimeInterval(86400))
        scheduler.scheduleBackgroundWork()

        Task {
            await scheduler.processPendingTasks()
            try? await appState.mcpClient.connectToJarvisMCP(token: MCPKeychain.load())
        }

        // 15. Update last seen
        identityManager.updateLastSeen()
    }
}

/// Register all JARVIS tools with the tool manager
private func registerAllJARVISTools() {
    let toolManager = JARVISToolManager.shared
    let legacyRegistry = LegacyToolRegistry.shared
    
    // Research & Intelligence
    toolManager.register(StartResearchMissionTool.self)
    toolManager.register(CaptureThoughtTool.self)
    
    // Device Diagnostics
    toolManager.register(DeviceDiagnosticsTool.self)
    
    // Voice Tools
    legacyRegistry.register(StartVoiceSessionTool())
    legacyRegistry.register(StopVoiceSessionTool())
    
    // Model Management
    legacyRegistry.register(LoadModelTool())
    legacyRegistry.register(UnloadModelTool())
    legacyRegistry.register(DownloadModelTool())
    legacyRegistry.register(DeleteModelTool())
    
    // Memory Tools
    legacyRegistry.register(SearchMemoryTool())
    legacyRegistry.register(ClearMemoryTool())
    
    // MCP Tools
    legacyRegistry.register(ConnectMCPTool())
    legacyRegistry.register(DisconnectMCPTool())
    legacyRegistry.register(ExecuteMCPTool())
    
    // System Tools
    legacyRegistry.register(SystemInfoTool())
    legacyRegistry.register(BatteryStatusTool())
    legacyRegistry.register(NetworkStatusTool())
    
    // Settings Tools
    legacyRegistry.register(UpdateSettingsTool())
    legacyRegistry.register(GetSettingsTool())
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
    }
}

struct JARVISWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "com.sanju.jarvis.agi.widget", provider: JARVISWidgetTimelineProvider()) { _ in
            Text("JARVIS")
        }
        .configurationDisplayName("JARVIS")
        .description("JARVIS status widget")
    }
}

struct JARVISWidgetEntry: TimelineEntry {
    let date: Date
}

struct JARVISWidgetTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> JARVISWidgetEntry {
        JARVISWidgetEntry(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (JARVISWidgetEntry) -> Void) {
        completion(JARVISWidgetEntry(date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<JARVISWidgetEntry>) -> Void) {
        completion(Timeline(entries: [JARVISWidgetEntry(date: Date())], policy: .never))
    }
}

