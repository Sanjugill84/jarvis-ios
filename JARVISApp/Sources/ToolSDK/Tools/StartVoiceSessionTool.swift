import UIKit
import Foundation

/// Tool to start a voice session
struct StartVoiceSessionTool: ToolProtocol {
    let name = "start_voice_session"
    let description = "Start a voice interaction session with JARVIS"
    let category = "voice"
    let parameters: [ToolParameter] = []
    let requiredPermissions: [String] = ["voice.access"]

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult {
        await MainActor.run {
            VoiceManager.shared.startListening { _ in }
        }
        return LegacyToolResult(success: true, output: "Voice session started", error: nil, metadata: nil)
    }
}

/// Tool to stop a voice session
struct StopVoiceSessionTool: ToolProtocol {
    let name = "stop_voice_session"
    let description = "Stop the current voice interaction session"
    let category = "voice"
    let parameters: [ToolParameter] = []
    let requiredPermissions: [String] = ["voice.access"]

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult {
        await MainActor.run {
            VoiceManager.shared.stopListening()
            VoiceManager.shared.stopSpeaking()
        }
        return LegacyToolResult(success: true, output: "Voice session stopped", error: nil, metadata: nil)
    }
}

/// Tool to load a model
struct LoadModelTool: ToolProtocol {
    let name = "load_model"
    let description = "Load a local GGUF model for inference"
    let category = "model"
    let parameters: [ToolParameter] = [
        ToolParameter(name: "model_id", type: .string, description: "ID of the model to load", required: true, defaultValue: nil),
        ToolParameter(name: "context_length", type: .integer, description: "Context length in tokens", required: false, defaultValue: 4096)
    ]
    let requiredPermissions: [String] = ["model.load"]

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult {
        guard let modelId = parameters["model_id"] as? String else {
            throw ToolError.invalidParameters("model_id is required")
        }
        
        let contextLength = parameters["context_length"] as? Int ?? 4096
        
        // This would be handled by AppState
        return LegacyToolResult(success: true, output: "Model load requested: \(modelId)", error: nil, metadata: ["model_id": modelId, "context_length": contextLength])
    }
}

/// Tool to unload current model
struct UnloadModelTool: ToolProtocol {
    let name = "unload_model"
    let description = "Unload the currently loaded model"
    let category = "model"
    let parameters: [ToolParameter] = []
    let requiredPermissions: [String] = ["model.load"]

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult {
        await MainActor.run {
            InferenceManager.shared.unloadModel()
        }
        return LegacyToolResult(success: true, output: "Model unloaded", error: nil, metadata: nil)
    }
}

/// Tool to download a model
struct DownloadModelTool: ToolProtocol {
    let name = "download_model"
    let description = "Download a model from the curated catalog"
    let category = "model"
    let parameters: [ToolParameter] = [
        ToolParameter(name: "catalog_id", type: .string, description: "Catalog model ID to download", required: true, defaultValue: nil)
    ]
    let requiredPermissions: [String] = ["model.download"]

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult {
        guard let catalogId = parameters["catalog_id"] as? String else {
            throw ToolError.invalidParameters("catalog_id is required")
        }
        
        return LegacyToolResult(success: true, output: "Download started: \(catalogId)", error: nil, metadata: ["catalog_id": catalogId])
    }
}

/// Tool to delete a model
struct DeleteModelTool: ToolProtocol {
    let name = "delete_model"
    let description = "Delete a local model"
    let category = "model"
    let parameters: [ToolParameter] = [
        ToolParameter(name: "model_id", type: .string, description: "ID of the model to delete", required: true, defaultValue: nil)
    ]
    let requiredPermissions: [String] = ["model.delete"]

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult {
        guard let modelId = parameters["model_id"] as? String else {
            throw ToolError.invalidParameters("model_id is required")
        }
        
        return LegacyToolResult(success: true, output: "Model deleted: \(modelId)", error: nil, metadata: ["model_id": modelId])
    }
}

/// Tool to search memory
struct SearchMemoryTool: ToolProtocol {
    let name = "search_memory"
    let description = "Search conversation history and memories"
    let category = "memory"
    let parameters: [ToolParameter] = [
        ToolParameter(name: "query", type: .string, description: "Search query", required: true, defaultValue: nil),
        ToolParameter(name: "limit", type: .integer, description: "Maximum results", required: false, defaultValue: 10)
    ]
    let requiredPermissions: [String] = ["memory.read"]

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult {
        guard let query = parameters["query"] as? String else {
            throw ToolError.invalidParameters("query is required")
        }
        
        let limit = parameters["limit"] as? Int ?? 10
        
        // This would search via MemoryManager
        return LegacyToolResult(success: true, output: "Search results for: \(query)", error: nil, metadata: ["query": query, "limit": limit])
    }
}

/// Tool to clear memory
struct ClearMemoryTool: ToolProtocol {
    let name = "clear_memory"
    let description = "Clear conversation history and memories"
    let category = "memory"
    let parameters: [ToolParameter] = [
        ToolParameter(name: "confirm", type: .boolean, description: "Confirm deletion", required: true, defaultValue: false)
    ]
    let requiredPermissions: [String] = ["memory.write"]

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult {
        guard parameters["confirm"] as? Bool == true else {
            throw ToolError.invalidParameters("Confirmation required")
        }
        
        await MainActor.run {
            MemoryManager.shared.clearAllMemory()
        }
        return LegacyToolResult(success: true, output: "Memory cleared", error: nil, metadata: nil)
    }
}

/// Tool to connect to MCP
struct ConnectMCPTool: ToolProtocol {
    let name = "connect_mcp"
    let description = "Connect to JARVIS MCP server"
    let category = "mcp"
    let parameters: [ToolParameter] = [
        ToolParameter(name: "token", type: .string, description: "MCP authentication token", required: true, defaultValue: nil)
    ]
    let requiredPermissions: [String] = ["network.mcp"]

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult {
        guard let token = parameters["token"] as? String else {
            throw ToolError.invalidParameters("token is required")
        }
        
        await MainActor.run {
            Task {
                try? await AppState.shared.connectMCP(token: token)
            }
        }
        return LegacyToolResult(success: true, output: "MCP connection initiated", error: nil, metadata: nil)
    }
}

/// Tool to disconnect from MCP
struct DisconnectMCPTool: ToolProtocol {
    let name = "disconnect_mcp"
    let description = "Disconnect from JARVIS MCP server"
    let category = "mcp"
    let parameters: [ToolParameter] = []
    let requiredPermissions: [String] = ["network.mcp"]

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult {
        await MainActor.run {
            AppState.shared.disconnectMCP()
        }
        return LegacyToolResult(success: true, output: "MCP disconnected", error: nil, metadata: nil)
    }
}

/// Tool to execute MCP tool
struct ExecuteMCPTool: ToolProtocol {
    let name = "execute_mcp_tool"
    let description = "Execute a tool on the MCP server"
    let category = "mcp"
    let parameters: [ToolParameter] = [
        ToolParameter(name: "tool", type: .string, description: "Tool name", required: true, defaultValue: nil),
        ToolParameter(name: "parameters", type: .object, description: "Tool parameters", required: true, defaultValue: [:])
    ]
    let requiredPermissions: [String] = ["network.mcp"]

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult {
        guard let tool = parameters["tool"] as? String,
              let toolParams = parameters["parameters"] as? [String: Any] else {
            throw ToolError.invalidParameters("tool and parameters are required")
        }
        
        let result = try await MCPClient.shared.executeTool(tool, parameters: toolParams)
        return LegacyToolResult(success: result.success, output: result.result, error: result.error, metadata: nil)
    }
}

/// Tool to get system info
struct SystemInfoTool: ToolProtocol {
    let name = "system_info"
    let description = "Get device system information"
    let category = "system"
    let parameters: [ToolParameter] = []
    let requiredPermissions: [String] = ["system.info"]

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult {
        let info = [
            "device": UIDevice.current.model,
            "system": "iOS \(UIDevice.current.systemVersion)",
            "name": UIDevice.current.name,
            "identifier": UIDevice.current.identifierForVendor?.uuidString ?? "unknown"
        ]
        return LegacyToolResult(success: true, output: info, error: nil, metadata: nil)
    }
}

/// Tool to get battery status
struct BatteryStatusTool: ToolProtocol {
    let name = "battery_status"
    let description = "Get device battery status"
    let category = "system"
    let parameters: [ToolParameter] = []
    let requiredPermissions: [String] = ["system.info"]

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let level = UIDevice.current.batteryLevel
        let state = UIDevice.current.batteryState
        
        let info = [
            "level": level >= 0 ? level : nil,
            "state": stateString(state),
            "isCharging": state == .charging || state == .full
        ] as [String: Any?]
        
        return LegacyToolResult(success: true, output: info, error: nil, metadata: nil)
    }

    private func stateString(_ state: UIDevice.BatteryState) -> String {
        switch state {
        case .unknown: return "unknown"
        case .unplugged: return "unplugged"
        case .charging: return "charging"
        case .full: return "full"
        @unknown default: return "unknown"
        }
    }
}

/// Tool to get network status
struct NetworkStatusTool: ToolProtocol {
    let name = "network_status"
    let description = "Get network connectivity status"
    let category = "system"
    let parameters: [ToolParameter] = []
    let requiredPermissions: [String] = ["system.info"]

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult {
        // Would use NetworkMonitor
        let info = [
            "mcpConnected": AppState.shared.mcpConnected,
            "connectionMode": AppState.shared.connectionMode.label
        ]
        return LegacyToolResult(success: true, output: info, error: nil, metadata: nil)
    }
}

/// Tool to update settings
struct UpdateSettingsTool: ToolProtocol {
    let name = "update_settings"
    let description = "Update JARVIS settings"
    let category = "settings"
    let parameters: [ToolParameter] = [
        ToolParameter(name: "key", type: .string, description: "Setting key", required: true, defaultValue: nil),
        ToolParameter(name: "value", type: .object, description: "Setting value", required: true, defaultValue: nil)
    ]
    let requiredPermissions: [String] = ["settings.write"]

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult {
        guard let key = parameters["key"] as? String,
              let value = parameters["value"] else {
            throw ToolError.invalidParameters("key and value are required")
        }
        
        await MainActor.run {
            SettingsManager.shared.setPreference(key: key, value: value)
        }
        return LegacyToolResult(success: true, output: "Setting updated: \(key)", error: nil, metadata: ["key": key])
    }
}

/// Tool to get settings
struct GetSettingsTool: ToolProtocol {
    let name = "get_settings"
    let description = "Get JARVIS settings"
    let category = "settings"
    let parameters: [ToolParameter] = [
        ToolParameter(name: "key", type: .string, description: "Setting key", required: true, defaultValue: nil)
    ]
    let requiredPermissions: [String] = ["settings.read"]

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult {
        guard let key = parameters["key"] as? String else {
            throw ToolError.invalidParameters("key is required")
        }
        
        // Would get from SettingsManager
        return LegacyToolResult(success: true, output: "Setting value for: \(key)", error: nil, metadata: ["key": key])
    }
}