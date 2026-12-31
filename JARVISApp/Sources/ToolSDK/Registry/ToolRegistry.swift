//
//  ToolRegistry.swift
//  JARVISApp
//
//  JARVIS Tool SDK — Tool Registry
//  Central registry for all JARVIS tools with auto-registration.
//  Tools register themselves via static `registerAll` calls.
//  The Tool Manager provides execution, audit logging, and self-testing.
//

import Foundation

// MARK: - Tool Registry

/// Central registry for all JARVIS tools.
/// Tools call `JARVISToolRegistry.register(_:)` in their `init()` or via a static initializer.
@MainActor
public final class JARVISToolRegistry: ObservableObject, Sendable {
    public static let shared = JARVISToolRegistry()

    @Published public var entries: [ToolRegistryEntry] = []
    @Published public var executionLog: [ToolAuditRecord] = []

    private var tools: [String: any JARVISTool] = [:]
    private var lock = NSLock()

    private init() {}

    /// Register a tool type. Instantiates it and records its metadata.
    public func register<T: JARVISTool>(_ type: T.Type) {
        let id = type.toolId
        lock.lock()
        defer { lock.unlock() }
        guard tools[id] == nil else { return }
        let instance = type.init()
        tools[id] = instance
        entries.append(ToolRegistryEntry(tool: instance))
        entries.sort { $0.name < $1.name }
    }

    /// Register multiple tool types.
    public func registerAll<T: JARVISTool>(_ types: [T.Type]) {
        for type in types { register(type) }
    }

    /// Get a tool instance by ID.
    public func tool(for id: String) -> (any JARVISTool)? {
        lock.lock()
        defer { lock.unlock() }
        return tools[id]
    }

    /// Get all registered tool entries (for UI display).
    public var allEntries: [ToolRegistryEntry] {
        lock.lock()
        defer { lock.unlock() }
        return entries
    }

    /// Get audit log entries for a specific tool.
    public func auditLog(for toolId: String) -> [ToolAuditRecord] {
        lock.lock()
        defer { lock.unlock() }
        return executionLog.filter { $0.toolId == toolId }
    }

    /// Clear audit log.
    public func clearAuditLog() {
        lock.lock()
        defer { lock.unlock() }
        executionLog.removeAll()
    }

    /// Record an execution result (called by JARVISToolManager).
    public func recordExecution(_ result: ToolExecutionResult) {
        lock.lock()
        defer { lock.unlock() }
        let toolName = tools[result.toolId].map { type(of: $0).toolName } ?? result.toolId
        let record = ToolAuditRecord(
            toolId: result.toolId,
            toolName: toolName,
            invocationId: result.invocationId,
            success: result.success,
            error: result.error,
            durationMs: result.durationMs,
            timestamp: result.completedAt,
            capabilitiesRequired: result.capabilitiesRequired,
            permissionsGranted: result.permissionsGranted
        )
        executionLog.append(record)
        if executionLog.count > 1000 {
            executionLog = Array(executionLog.suffix(1000))
        }
    }
}

// MARK: - Convenience registration helper

extension JARVISTool {
    /// Register this tool type with the shared registry.
    @MainActor
    public static func registerWithRegistry() {
        JARVISToolRegistry.shared.register(Self.self)
    }
}

// MARK: - Pre-registered tool list

/// Call this once at app launch to register all JARVIS tools.
@MainActor
public func registerAllJARVISTools() {
    // Registry powers tool discovery and audit views.
    JARVISToolRegistry.shared.register(CaptureThoughtTool.self)
    JARVISToolRegistry.shared.register(DeviceDiagnosticsTool.self)
    JARVISToolRegistry.shared.register(StartResearchMissionTool.self)

    // Device Control Tools - iPhone control capabilities
    JARVISToolRegistry.shared.register(GetDeviceStatusTool.self)
    JARVISToolRegistry.shared.register(SetBrightnessTool.self)
    JARVISToolRegistry.shared.register(SetVolumeTool.self)
    JARVISToolRegistry.shared.register(ToggleFlashlightTool.self)
    JARVISToolRegistry.shared.register(RunShortcutTool.self)
    JARVISToolRegistry.shared.register(OpenAppTool.self)
    JARVISToolRegistry.shared.register(GetNetworkInfoTool.self)
    JARVISToolRegistry.shared.register(ExecuteVMCommandTool.self)
    JARVISToolRegistry.shared.register(VibrationFeedbackTool.self)
    JARVISToolRegistry.shared.register(ScreenRecordingTool.self)
    JARVISToolRegistry.shared.register(ScreenshotTool.self)
    JARVISToolRegistry.shared.register(BatteryOptimizationTool.self)

    // Manager powers execution from App Intents and native tool calls.
    JARVISToolManager.shared.register(CaptureThoughtTool.self)
    JARVISToolManager.shared.register(DeviceDiagnosticsTool.self)
    JARVISToolManager.shared.register(StartResearchMissionTool.self)
    JARVISToolManager.shared.register(GetDeviceStatusTool.self)
    JARVISToolManager.shared.register(SetBrightnessTool.self)
    JARVISToolManager.shared.register(SetVolumeTool.self)
    JARVISToolManager.shared.register(ToggleFlashlightTool.self)
    JARVISToolManager.shared.register(RunShortcutTool.self)
    JARVISToolManager.shared.register(OpenAppTool.self)
    JARVISToolManager.shared.register(GetNetworkInfoTool.self)
    JARVISToolManager.shared.register(ExecuteVMCommandTool.self)
    JARVISToolManager.shared.register(VibrationFeedbackTool.self)
    JARVISToolManager.shared.register(ScreenRecordingTool.self)
    JARVISToolManager.shared.register(ScreenshotTool.self)
    JARVISToolManager.shared.register(BatteryOptimizationTool.self)
}
