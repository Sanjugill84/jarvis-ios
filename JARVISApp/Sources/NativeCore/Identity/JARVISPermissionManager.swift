import Foundation

/// Permission manager for JARVIS capabilities
@MainActor
final class JARVISPermissionManager: ObservableObject {
    static let shared = JARVISPermissionManager()

    @Published var permissions: [String: PermissionState] = [:]

    private let userDefaults = UserDefaults.standard
    private let permissionsKey = "JARVISPermissions"

    private init() {
        loadPermissions()
        registerDefaultPermissions()
    }

    func registerDefaultPermissions() {
        let defaults: [String: PermissionDefinition] = [
            // Voice permissions
            "voice.access": PermissionDefinition(
                id: "voice.access",
                name: "Voice Access",
                description: "Allow JARVIS to use microphone for voice input",
                category: .voice,
                defaultState: .notDetermined
            ),
            "voice.tts": PermissionDefinition(
                id: "voice.tts",
                name: "Text-to-Speech",
                description: "Allow JARVIS to speak responses",
                category: .voice,
                defaultState: .granted
            ),

            // Model permissions
            "model.load": PermissionDefinition(
                id: "model.load",
                name: "Load Models",
                description: "Allow loading local GGUF models",
                category: .model,
                defaultState: .granted
            ),
            "model.download": PermissionDefinition(
                id: "model.download",
                name: "Download Models",
                description: "Allow downloading models from the internet",
                category: .model,
                defaultState: .notDetermined
            ),
            "model.delete": PermissionDefinition(
                id: "model.delete",
                name: "Delete Models",
                description: "Allow deleting local models",
                category: .model,
                defaultState: .notDetermined
            ),

            // Memory permissions
            "memory.read": PermissionDefinition(
                id: "memory.read",
                name: "Read Memory",
                description: "Allow reading conversation history",
                category: .memory,
                defaultState: .granted
            ),
            "memory.write": PermissionDefinition(
                id: "memory.write",
                name: "Write Memory",
                description: "Allow saving conversations and memories",
                category: .memory,
                defaultState: .granted
            ),

            // Network permissions
            "network.mcp": PermissionDefinition(
                id: "network.mcp",
                name: "MCP Connection",
                description: "Allow connecting to JARVIS MCP server",
                category: .network,
                defaultState: .notDetermined
            ),
            "network.local": PermissionDefinition(
                id: "network.local",
                name: "Local Network",
                description: "Allow local network discovery",
                category: .network,
                defaultState: .notDetermined
            ),

            // System permissions
            "system.info": PermissionDefinition(
                id: "system.info",
                name: "System Information",
                description: "Allow access to device system info",
                category: .system,
                defaultState: .granted
            ),

            // Settings permissions
            "settings.read": PermissionDefinition(
                id: "settings.read",
                name: "Read Settings",
                description: "Allow reading JARVIS settings",
                category: .settings,
                defaultState: .granted
            ),
            "settings.write": PermissionDefinition(
                id: "settings.write",
                name: "Write Settings",
                description: "Allow modifying JARVIS settings",
                category: .settings,
                defaultState: .notDetermined
            )
        ]

        for (id, definition) in defaults {
            if permissions[id] == nil {
                permissions[id] = PermissionState(
                    definition: definition,
                    state: definition.defaultState,
                    grantedAt: nil
                )
            }
        }
        savePermissions()
    }

    func requestPermission(_ id: String) async -> PermissionState.State {
        guard var permission = permissions[id] else {
            return .denied
        }

        // In a real implementation, this would show system permission dialogs
        // For now, simulate granting
        permission.state = .granted
        permission.grantedAt = Date()
        permissions[id] = permission
        savePermissions()
        return .granted
    }

    func checkPermission(_ id: String) -> Bool {
        permissions[id]?.state == .granted
    }

    func revokePermission(_ id: String) {
        permissions[id]?.state = .denied
        permissions[id]?.grantedAt = nil
        savePermissions()
    }

    func getPermissionState(_ id: String) -> PermissionState? {
        permissions[id]
    }

    func getPermissions(for category: PermissionCategory) -> [PermissionState] {
        permissions.values
            .filter { $0.definition.category == category }
            .sorted { $0.definition.name < $1.definition.name }
    }

    private func loadPermissions() {
        if let data = userDefaults.data(forKey: permissionsKey),
           let perms = try? JSONDecoder().decode([String: PermissionState].self, from: data) {
            permissions = perms
        }
    }

    private func savePermissions() {
        if let data = try? JSONEncoder().encode(permissions) {
            userDefaults.set(data, forKey: permissionsKey)
        }
    }
}

// MARK: - Permission Types

struct PermissionDefinition: Codable {
    let id: String
    let name: String
    let description: String
    let category: PermissionCategory
    let defaultState: PermissionState.State
}

struct PermissionState: Codable {
    let definition: PermissionDefinition
    var state: State
    var grantedAt: Date?

    enum State: String, Codable {
        case notDetermined = "Not Determined"
        case granted = "Granted"
        case denied = "Denied"
        case restricted = "Restricted"
    }
}

enum PermissionCategory: String, Codable, CaseIterable {
    case voice = "Voice"
    case model = "Models"
    case memory = "Memory"
    case network = "Network"
    case system = "System"
    case settings = "Settings"
}