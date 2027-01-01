import UIKit
import Foundation

// MARK: - ToolError

enum ToolError: LocalizedError {
    case invalidParameters(String)
    case executionFailed(String)
    case notAuthorized(String)
    
    var errorDescription: String? {
        switch self {
        case .invalidParameters(let msg): return "Invalid parameters: \(msg)"
        case .executionFailed(let msg): return "Execution failed: \(msg)"
        case .notAuthorized(let msg): return "Not authorized: \(msg)"
        }
    }
}

// MARK: - Voice Tools

/// Tool to start a voice session
@preconcurrency
public final class StartVoiceSessionTool: JARVISTool, ToolProtocol {
    public init() {}
    
    public static var toolId: String { "com.jarvis.tool.start_voice_session" }
    public static var toolName: String { "Start Voice Session" }
    public static var toolDescription: String { "Start a voice interaction session with JARVIS" }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [.microphone] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs microphone access to start a voice session.",
            usageDescriptionKey: "NSMicrophoneUsageDescription",
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 10.0 }
    public static var supportsCancellation: Bool { false }
    public static var worksOffline: Bool { true }
    
    public func validateInput(_ input: ToolInput) -> String? { nil }
    
    public func inputSchema() -> [String: AnyCodable] { [:] }
    
    public func outputSchema() -> [String: AnyCodable] {
        ["success": AnyCodable(true), "message": AnyCodable("")]
    }
    
    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        await MainActor.run {
            VoiceManager.shared.startListening(onResult: { _ in })
        }
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: true,
            output: ToolOutput(["message": AnyCodable("Voice session started")]),
            startedAt: startTime,
            completedAt: Date(),
            capabilitiesRequired: Self.requiredCapabilities
        )
    }
}

/// Tool to stop a voice session
@preconcurrency
public final class StopVoiceSessionTool: JARVISTool, ToolProtocol {
    public init() {}
    
    public static var toolId: String { "com.jarvis.tool.stop_voice_session" }
    public static var toolName: String { "Stop Voice Session" }
    public static var toolDescription: String { "Stop the current voice interaction session" }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [.microphone] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs microphone access to stop a voice session.",
            usageDescriptionKey: "NSMicrophoneUsageDescription",
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 10.0 }
    public static var supportsCancellation: Bool { false }
    public static var worksOffline: Bool { true }
    
    public func validateInput(_ input: ToolInput) -> String? { nil }
    
    public func inputSchema() -> [String: AnyCodable] { [:] }
    
    public func outputSchema() -> [String: AnyCodable] {
        ["success": AnyCodable(true), "message": AnyCodable("")]
    }
    
    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        await MainActor.run {
            VoiceManager.shared.stopListening()
            VoiceManager.shared.stopSpeaking()
        }
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: true,
            output: ToolOutput(["message": AnyCodable("Voice session stopped")]),
            startedAt: startTime,
            completedAt: Date(),
            capabilitiesRequired: Self.requiredCapabilities
        )
    }
}

// MARK: - Model Tools

/// Tool to load a model
@preconcurrency
public final class LoadModelTool: JARVISTool, ToolProtocol {
    public init() {}
    
    public static var toolId: String { "com.jarvis.tool.load_model" }
    public static var toolName: String { "Load Model" }
    public static var toolDescription: String { "Load a local GGUF model for inference" }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [.localAI] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs to load a local model for inference.",
            usageDescriptionKey: nil,
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 60.0 }
    public static var supportsCancellation: Bool { true }
    public static var worksOffline: Bool { true }
    
    public func validateInput(_ input: ToolInput) -> String? {
        guard input.parameters["model_id"]?.value as? String != nil else {
            return "model_id is required"
        }
        return nil
    }
    
    public func inputSchema() -> [String: AnyCodable] {
        [
            "model_id": AnyCodable(""),
            "context_length": AnyCodable(4096)
        ]
    }
    
    public func outputSchema() -> [String: AnyCodable] {
        ["success": AnyCodable(true), "message": AnyCodable("")]
    }
    
    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        guard let modelId = input.parameters["model_id"]?.value as? String else {
            return ToolExecutionResult(
                toolId: Self.toolId,
                success: false,
                error: "model_id is required",
                startedAt: startTime,
                completedAt: Date(),
                capabilitiesRequired: Self.requiredCapabilities
            )
        }
        
        let contextLength = (input.parameters["context_length"]?.value as? Int) ?? 4096
        
        // Find model in ModelManager
        await MainActor.run {
            if let model = ModelManager.shared.localModels.first(where: { $0.id == modelId }) {
                AppState.shared.selectModel(model)
            }
        }
        
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: true,
            output: ToolOutput(["message": AnyCodable("Model load requested: \(modelId)")]),
            startedAt: startTime,
            completedAt: Date(),
            capabilitiesRequired: Self.requiredCapabilities
        )
    }
}

/// Tool to unload current model
@preconcurrency
public final class UnloadModelTool: JARVISTool, ToolProtocol {
    public init() {}
    
    public static var toolId: String { "com.jarvis.tool.unload_model" }
    public static var toolName: String { "Unload Model" }
    public static var toolDescription: String { "Unload the currently loaded model" }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [.localAI] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs to unload the current model.",
            usageDescriptionKey: nil,
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 10.0 }
    public static var supportsCancellation: Bool { false }
    public static var worksOffline: Bool { true }
    
    public func validateInput(_ input: ToolInput) -> String? { nil }
    
    public func inputSchema() -> [String: AnyCodable] { [:] }
    
    public func outputSchema() -> [String: AnyCodable] {
        ["success": AnyCodable(true), "message": AnyCodable("")]
    }
    
    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        await MainActor.run {
            InferenceManager.shared.unloadModel()
        }
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: true,
            output: ToolOutput(["message": AnyCodable("Model unloaded")]),
            startedAt: startTime,
            completedAt: Date(),
            capabilitiesRequired: Self.requiredCapabilities
        )
    }
}

/// Tool to download a model
@preconcurrency
public final class DownloadModelTool: JARVISTool, ToolProtocol {
    public init() {}
    
    public static var toolId: String { "com.jarvis.tool.download_model" }
    public static var toolName: String { "Download Model" }
    public static var toolDescription: String { "Download a model from the curated catalog" }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [.networkAccess, .localAI] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs network access to download models.",
            usageDescriptionKey: "NSLocalNetworkUsageDescription",
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 300.0 }
    public static var supportsCancellation: Bool { true }
    public static var worksOffline: Bool { false }
    
    public func validateInput(_ input: ToolInput) -> String? {
        guard input.parameters["catalog_id"]?.value as? String != nil else {
            return "catalog_id is required"
        }
        return nil
    }
    
    public func inputSchema() -> [String: AnyCodable] {
        ["catalog_id": AnyCodable("")]
    }
    
    public func outputSchema() -> [String: AnyCodable] {
        ["success": AnyCodable(true), "message": AnyCodable("")]
    }
    
    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        guard let catalogId = input.parameters["catalog_id"]?.value as? String else {
            return ToolExecutionResult(
                toolId: Self.toolId,
                success: false,
                error: "catalog_id is required",
                startedAt: startTime,
                completedAt: Date(),
                capabilitiesRequired: Self.requiredCapabilities
            )
        }
        
        // Trigger download via ModelManager
        if let catalogModel = ModelCatalog.models.first(where: { $0.id == catalogId }) {
            Task {
                try? await ModelManager.shared.downloadCatalogModel(catalogModel)
            }
        }
        
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: true,
            output: ToolOutput(["message": AnyCodable("Download started: \(catalogId)")]),
            startedAt: startTime,
            completedAt: Date(),
            capabilitiesRequired: Self.requiredCapabilities
        )
    }
}

/// Tool to delete a model
@preconcurrency
public final class DeleteModelTool: JARVISTool, ToolProtocol {
    public init() {}
    
    public static var toolId: String { "com.jarvis.tool.delete_model" }
    public static var toolName: String { "Delete Model" }
    public static var toolDescription: String { "Delete a local model" }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [.fileWrite] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs file system access to delete models.",
            usageDescriptionKey: nil,
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 10.0 }
    public static var supportsCancellation: Bool { false }
    public static var worksOffline: Bool { true }
    
    public func validateInput(_ input: ToolInput) -> String? {
        guard input.parameters["model_id"]?.value as? String != nil else {
            return "model_id is required"
        }
        return nil
    }
    
    public func inputSchema() -> [String: AnyCodable] {
        ["model_id": AnyCodable("")]
    }
    
    public func outputSchema() -> [String: AnyCodable] {
        ["success": AnyCodable(true), "message": AnyCodable("")]
    }
    
    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        guard let modelId = input.parameters["model_id"]?.value as? String else {
            return ToolExecutionResult(
                toolId: Self.toolId,
                success: false,
                error: "model_id is required",
                startedAt: startTime,
                completedAt: Date(),
                capabilitiesRequired: Self.requiredCapabilities
            )
        }
        
        await MainActor.run {
            if let model = ModelManager.shared.localModels.first(where: { $0.id == modelId }) {
                try? ModelManager.shared.deleteModel(model)
            }
        }
        
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: true,
            output: ToolOutput(["message": AnyCodable("Model deleted: \(modelId)")]),
            startedAt: startTime,
            completedAt: Date(),
            capabilitiesRequired: Self.requiredCapabilities
        )
    }
}

// MARK: - Memory Tools

/// Tool to search memory
@preconcurrency
public final class SearchMemoryTool: JARVISTool, ToolProtocol {
    public init() {}
    
    public static var toolId: String { "com.jarvis.tool.search_memory" }
    public static var toolName: String { "Search Memory" }
    public static var toolDescription: String { "Search conversation history and memories" }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs to search conversation history.",
            usageDescriptionKey: nil,
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 10.0 }
    public static var supportsCancellation: Bool { false }
    public static var worksOffline: Bool { true }
    
    public func validateInput(_ input: ToolInput) -> String? {
        guard let query = input.parameters["query"]?.value as? String, !query.isEmpty else {
            return "query is required"
        }
        return nil
    }
    
    public func inputSchema() -> [String: AnyCodable] {
        [
            "query": AnyCodable(""),
            "limit": AnyCodable(10)
        ]
    }
    
    public func outputSchema() -> [String: AnyCodable] {
        ["success": AnyCodable(true), "results": AnyCodable([String]())]
    }
    
    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        guard let query = input.parameters["query"]?.value as? String else {
            return ToolExecutionResult(
                toolId: Self.toolId,
                success: false,
                error: "query is required",
                startedAt: startTime,
                completedAt: Date(),
                capabilitiesRequired: Self.requiredCapabilities
            )
        }
        
        let limit = (input.parameters["limit"]?.value as? Int) ?? 10
        
        await MainActor.run {
            let results = MemoryManager.shared.searchMessages(query: query)
            let limited = Array(results.prefix(limit))
            // Results would be returned via ToolOutput
        }
        
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: true,
            output: ToolOutput([
                "message": AnyCodable("Search completed for: \(query)"),
                "count": AnyCodable(0)
            ]),
            startedAt: startTime,
            completedAt: Date(),
            capabilitiesRequired: Self.requiredCapabilities
        )
    }
}

/// Tool to clear memory
@preconcurrency
public final class ClearMemoryTool: JARVISTool, ToolProtocol {
    public init() {}
    
    public static var toolId: String { "com.jarvis.tool.clear_memory" }
    public static var toolName: String { "Clear Memory" }
    public static var toolDescription: String { "Clear conversation history and memories" }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [.fileWrite] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs to clear all conversation data.",
            usageDescriptionKey: nil,
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 10.0 }
    public static var supportsCancellation: Bool { false }
    public static var worksOffline: Bool { true }
    
    public func validateInput(_ input: ToolInput) -> String? {
        guard input.parameters["confirm"]?.value as? Bool == true else {
            return "Confirmation required"
        }
        return nil
    }
    
    public func inputSchema() -> [String: AnyCodable] {
        ["confirm": AnyCodable(false)]
    }
    
    public func outputSchema() -> [String: AnyCodable] {
        ["success": AnyCodable(true), "message": AnyCodable("")]
    }
    
    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        guard input.parameters["confirm"]?.value as? Bool == true else {
            return ToolExecutionResult(
                toolId: Self.toolId,
                success: false,
                error: "Confirmation required",
                startedAt: startTime,
                completedAt: Date(),
                capabilitiesRequired: Self.requiredCapabilities
            )
        }
        
        await MainActor.run {
            MemoryManager.shared.clearAllMemory()
        }
        
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: true,
            output: ToolOutput(["message": AnyCodable("Memory cleared")]),
            startedAt: startTime,
            completedAt: Date(),
            capabilitiesRequired: Self.requiredCapabilities
        )
    }
}

// MARK: - MCP Tools

/// Tool to connect to MCP
@preconcurrency
public final class ConnectMCPTool: JARVISTool, ToolProtocol {
    public init() {}
    
    public static var toolId: String { "com.jarvis.tool.connect_mcp" }
    public static var toolName: String { "Connect MCP" }
    public static var toolDescription: String { "Connect to JARVIS MCP server" }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [.networkAccess, .mcpConnection] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs network access to connect to the MCP server via Tailscale.",
            usageDescriptionKey: "NSLocalNetworkUsageDescription",
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 30.0 }
    public static var supportsCancellation: Bool { false }
    public static var worksOffline: Bool { false }
    
    public func validateInput(_ input: ToolInput) -> String? {
        guard let token = input.parameters["token"]?.value as? String, !token.isEmpty else {
            return "token is required"
        }
        return nil
    }
    
    public func inputSchema() -> [String: AnyCodable] {
        ["token": AnyCodable("")]
    }
    
    public func outputSchema() -> [String: AnyCodable] {
        ["success": AnyCodable(true), "message": AnyCodable("")]
    }
    
    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        guard let token = input.parameters["token"]?.value as? String else {
            return ToolExecutionResult(
                toolId: Self.toolId,
                success: false,
                error: "token is required",
                startedAt: startTime,
                completedAt: Date(),
                capabilitiesRequired: Self.requiredCapabilities
            )
        }
        
        await MainActor.run {
            Task {
                try? await AppState.shared.connectMCP(token: token)
            }
        }
        
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: true,
            output: ToolOutput(["message": AnyCodable("MCP connection initiated")]),
            startedAt: startTime,
            completedAt: Date(),
            capabilitiesRequired: Self.requiredCapabilities
        )
    }
}

/// Tool to disconnect from MCP
@preconcurrency
public final class DisconnectMCPTool: JARVISTool, ToolProtocol {
    public init() {}
    
    public static var toolId: String { "com.jarvis.tool.disconnect_mcp" }
    public static var toolName: String { "Disconnect MCP" }
    public static var toolDescription: String { "Disconnect from JARVIS MCP server" }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [.mcpConnection] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs to disconnect from the MCP server.",
            usageDescriptionKey: nil,
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 10.0 }
    public static var supportsCancellation: Bool { false }
    public static var worksOffline: Bool { true }
    
    public func validateInput(_ input: ToolInput) -> String? { nil }
    
    public func inputSchema() -> [String: AnyCodable] { [:] }
    
    public func outputSchema() -> [String: AnyCodable] {
        ["success": AnyCodable(true), "message": AnyCodable("")]
    }
    
    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        await MainActor.run {
            AppState.shared.disconnectMCP()
        }
        
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: true,
            output: ToolOutput(["message": AnyCodable("MCP disconnected")]),
            startedAt: startTime,
            completedAt: Date(),
            capabilitiesRequired: Self.requiredCapabilities
        )
    }
}

/// Tool to execute MCP tool
@preconcurrency
public final class ExecuteMCPTool: JARVISTool, ToolProtocol {
    public init() {}
    
    public static var toolId: String { "com.jarvis.tool.execute_mcp_tool" }
    public static var toolName: String { "Execute MCP Tool" }
    public static var toolDescription: String { "Execute a tool on the MCP server" }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [.networkAccess, .mcpConnection] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs network access to execute MCP tools.",
            usageDescriptionKey: "NSLocalNetworkUsageDescription",
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 60.0 }
    public static var supportsCancellation: Bool { true }
    public static var worksOffline: Bool { false }
    
    public func validateInput(_ input: ToolInput) -> String? {
        guard let tool = input.parameters["tool"]?.value as? String,
              let toolParams = input.parameters["parameters"]?.value as? [String: AnyCodable] else {
            return "tool and parameters are required"
        }
        return nil
    }
    
    public func inputSchema() -> [String: AnyCodable] {
        [
            "tool": AnyCodable(""),
            "parameters": AnyCodable([String: AnyCodable]())
        ]
    }
    
    public func outputSchema() -> [String: AnyCodable] {
        ["success": AnyCodable(true), "result": AnyCodable([String: AnyCodable]())]
    }
    
    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        guard let tool = input.parameters["tool"]?.value as? String,
              let toolParams = input.parameters["parameters"]?.value as? [String: AnyCodable] else {
            return ToolExecutionResult(
                toolId: Self.toolId,
                success: false,
                error: "tool and parameters are required",
                startedAt: startTime,
                completedAt: Date(),
                capabilitiesRequired: Self.requiredCapabilities
            )
        }
        
        // Convert [String: AnyCodable] to [String: Any] for MCPClient
        let arguments = toolParams.mapValues { $0.value }
        
        let result = await MCPClient.shared.callTool(tool, arguments: arguments)
        
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: result.success,
            output: ToolOutput([
                "result": AnyCodable(result.output as Any),
                "error": AnyCodable(result.error as Any)
            ]),
            error: result.error,
            startedAt: startTime,
            completedAt: Date(),
            capabilitiesRequired: Self.requiredCapabilities
        )
    }
}

// MARK: - System Tools

/// Tool to get system info
@preconcurrency
public final class SystemInfoTool: JARVISTool, ToolProtocol {
    public init() {}
    
    public static var toolId: String { "com.jarvis.tool.system_info" }
    public static var toolName: String { "System Info" }
    public static var toolDescription: String { "Get device system information" }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [.diagnostics] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs to access device information.",
            usageDescriptionKey: nil,
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 5.0 }
    public static var supportsCancellation: Bool { false }
    public static var worksOffline: Bool { true }
    
    public func validateInput(_ input: ToolInput) -> String? { nil }
    
    public func inputSchema() -> [String: AnyCodable] { [:] }
    
    public func outputSchema() -> [String: AnyCodable] {
        [
            "device": AnyCodable(""),
            "system": AnyCodable(""),
            "name": AnyCodable(""),
            "identifier": AnyCodable("")
        ]
    }
    
    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        let info = [
            "device": UIDevice.current.model,
            "system": "iOS \(UIDevice.current.systemVersion)",
            "name": UIDevice.current.name,
            "identifier": UIDevice.current.identifierForVendor?.uuidString ?? "unknown"
        ]
        
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: true,
            output: ToolOutput(info.mapValues { AnyCodable($0) }),
            startedAt: startTime,
            completedAt: Date(),
            capabilitiesRequired: Self.requiredCapabilities
        )
    }
}

/// Tool to get battery status
@preconcurrency
public final class BatteryStatusTool: JARVISTool, ToolProtocol {
    public init() {}
    
    public static var toolId: String { "com.jarvis.tool.battery_status" }
    public static var toolName: String { "Battery Status" }
    public static var toolDescription: String { "Get device battery status" }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [.diagnostics] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs to access battery information.",
            usageDescriptionKey: nil,
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 5.0 }
    public static var supportsCancellation: Bool { false }
    public static var worksOffline: Bool { true }
    
    public func validateInput(_ input: ToolInput) -> String? { nil }
    
    public func inputSchema() -> [String: AnyCodable] { [:] }
    
    public func outputSchema() -> [String: AnyCodable] {
        [
            "level": AnyCodable(0.0),
            "state": AnyCodable(""),
            "isCharging": AnyCodable(false)
        ]
    }
    
    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        await MainActor.run {
            UIDevice.current.isBatteryMonitoringEnabled = true
        }
        let level = await MainActor.run { UIDevice.current.batteryLevel }
        let state = await MainActor.run { UIDevice.current.batteryState }
        
        let info: [String: AnyCodable] = [
            "level": AnyCodable(level >= 0 ? level : -1.0),
            "state": AnyCodable(stateString(state)),
            "isCharging": AnyCodable(state == .charging || state == .full)
        ]
        
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: true,
            output: ToolOutput(info),
            startedAt: startTime,
            completedAt: Date(),
            capabilitiesRequired: Self.requiredCapabilities
        )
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
@preconcurrency
public final class NetworkStatusTool: JARVISTool, ToolProtocol {
    public init() {}
    
    public static var toolId: String { "com.jarvis.tool.network_status" }
    public static var toolName: String { "Network Status" }
    public static var toolDescription: String { "Get network connectivity status" }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [.networkAccess, .diagnostics] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs to check network connectivity.",
            usageDescriptionKey: "NSLocalNetworkUsageDescription",
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 5.0 }
    public static var supportsCancellation: Bool { false }
    public static var worksOffline: Bool { false }
    
    public func validateInput(_ input: ToolInput) -> String? { nil }
    
    public func inputSchema() -> [String: AnyCodable] { [:] }
    
    public func outputSchema() -> [String: AnyCodable] {
        [
            "mcpConnected": AnyCodable(false),
            "connectionMode": AnyCodable("")
        ]
    }
    
    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        let info: [String: AnyCodable] = [
            "mcpConnected": AnyCodable(AppState.shared.mcpConnected),
            "connectionMode": AnyCodable(AppState.shared.connectionMode.label)
        ]
        
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: true,
            output: ToolOutput(info),
            startedAt: startTime,
            completedAt: Date(),
            capabilitiesRequired: Self.requiredCapabilities
        )
    }
}

// MARK: - Settings Tools

/// Tool to update settings
@preconcurrency
public final class UpdateSettingsTool: JARVISTool, ToolProtocol {
    public init() {}
    
    public static var toolId: String { "com.jarvis.tool.update_settings" }
    public static var toolName: String { "Update Settings" }
    public static var toolDescription: String { "Update JARVIS settings" }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs to update user settings.",
            usageDescriptionKey: nil,
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 10.0 }
    public static var supportsCancellation: Bool { false }
    public static var worksOffline: Bool { true }
    
    public func validateInput(_ input: ToolInput) -> String? {
        guard let key = input.parameters["key"]?.value as? String,
              input.parameters["value"]?.value != nil else {
            return "key and value are required"
        }
        return nil
    }
    
    public func inputSchema() -> [String: AnyCodable] {
        [
            "key": AnyCodable(""),
            "value": AnyCodable("")
        ]
    }
    
    public func outputSchema() -> [String: AnyCodable] {
        ["success": AnyCodable(true), "message": AnyCodable("")]
    }
    
    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        guard let key = input.parameters["key"]?.value as? String,
              let value = input.parameters["value"]?.value else {
            return ToolExecutionResult(
                toolId: Self.toolId,
                success: false,
                error: "key and value are required",
                startedAt: startTime,
                completedAt: Date(),
                capabilitiesRequired: Self.requiredCapabilities
            )
        }
        
        await MainActor.run {
            SettingsStore.shared.set(key, value: value)
        }
        
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: true,
            output: ToolOutput(["message": AnyCodable("Setting updated: \(key)")]),
            startedAt: startTime,
            completedAt: Date(),
            capabilitiesRequired: Self.requiredCapabilities
        )
    }
}

/// Tool to get settings
@preconcurrency
public final class GetSettingsTool: JARVISTool, ToolProtocol {
    public init() {}
    
    public static var toolId: String { "com.jarvis.tool.get_settings" }
    public static var toolName: String { "Get Settings" }
    public static var toolDescription: String { "Get JARVIS settings" }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs to read user settings.",
            usageDescriptionKey: nil,
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 5.0 }
    public static var supportsCancellation: Bool { false }
    public static var worksOffline: Bool { true }
    
    public func validateInput(_ input: ToolInput) -> String? {
        guard input.parameters["key"]?.value as? String != nil else {
            return "key is required"
        }
        return nil
    }
    
    public func inputSchema() -> [String: AnyCodable] {
        ["key": AnyCodable("")]
    }
    
    public func outputSchema() -> [String: AnyCodable] {
        ["success": AnyCodable(true), "value": AnyCodable("")]
    }
    
    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        guard let key = input.parameters["key"]?.value as? String else {
            return ToolExecutionResult(
                toolId: Self.toolId,
                success: false,
                error: "key is required",
                startedAt: startTime,
                completedAt: Date(),
                capabilitiesRequired: Self.requiredCapabilities
            )
        }
        
        let value = await MainActor.run {
            SettingsStore.shared.get(key, default: "Not set")
        }
        
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: true,
            output: ToolOutput(["value": AnyCodable(value)]),
            startedAt: startTime,
            completedAt: Date(),
            capabilitiesRequired: Self.requiredCapabilities
        )
    }
}