import SwiftUI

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

    var body: some Scene {
        WindowGroup {
            OwnerScreen {
            CommandCenterNavigation()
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
                .onAppear {
                    initializeJARVIS()
                }
                .onOpenURL { url in
                    handleOpenURL(url)
                }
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

        // 7. Seed recurring work once; iOS will decide when background windows run.
        scheduler.ensureRecurringTask(.healthCheck, scheduledAt: Date().addingTimeInterval(300))
        scheduler.ensureRecurringTask(.dataPrune, scheduledAt: Date().addingTimeInterval(3600))
        scheduler.ensureRecurringTask(.modelUpdate, scheduledAt: Date().addingTimeInterval(86400))
        scheduler.scheduleBackgroundWork()

        Task {
            await scheduler.processPendingTasks()
            await appState.mcpClient.connectToJarvisMCP(token: MCPKeychain.load())
        }

        // 8. Update last seen
        identityManager.updateLastSeen()
    }
}
