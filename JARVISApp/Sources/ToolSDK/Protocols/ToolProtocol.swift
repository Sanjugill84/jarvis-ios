//
//  ToolProtocol.swift
//  JARVISApp
//
//  JARVIS Tool SDK — Core protocol definitions.
//  Every JARVIS tool conforms to JARVISTool and provides:
//   - Unique identifier
//   - Description
//   - Typed input/output
//   - Permission manifest
//   - Capability requirements
//   - Execution handler with timeout
//   - Error handling
//   - Audit record
//   - Test suite
//

import Foundation

// MARK: - Tool Capability Requirements

/// Capabilities that a tool may require on the device.
public struct ToolCapability: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.rawValue = try container.decode(Int.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    /// Requires network access (Tailscale/LAN/internet)
    public static let networkAccess   = ToolCapability(rawValue: 1 << 0)
    /// Requires local model inference
    public static let localAI         = ToolCapability(rawValue: 1 << 1)
    /// Requires remote model inference
    public static let remoteAI        = ToolCapability(rawValue: 1 << 2)
    /// Requires microphone access
    public static let microphone      = ToolCapability(rawValue: 1 << 3)
    /// Requires camera access
    public static let camera          = ToolCapability(rawValue: 1 << 4)
    /// Requires photo library access
    public static let photoLibrary    = ToolCapability(rawValue: 1 << 5)
    /// Requires file system write access
    public static let fileWrite       = ToolCapability(rawValue: 1 << 6)
    /// Requires keychain access
    public static let keychain        = ToolCapability(rawValue: 1 << 7)
    /// Requires background execution
    public static let background      = ToolCapability(rawValue: 1 << 8)
    /// Requires notifications
    public static let notifications   = ToolCapability(rawValue: 1 << 9)
    /// Requires location access
    public static let location        = ToolCapability(rawValue: 1 << 10)
    /// Requires contacts access
    public static let contacts        = ToolCapability(rawValue: 1 << 11)
    /// Requires calendar access
    public static let calendar        = ToolCapability(rawValue: 1 << 12)
    /// Requires Shortcuts execution
    public static let shortcuts       = ToolCapability(rawValue: 1 << 13)
    /// Requires device diagnostics
    public static let diagnostics     = ToolCapability(rawValue: 1 << 14)
    /// Requires MCP server connection
    public static let mcpConnection   = ToolCapability(rawValue: 1 << 15)
}

// MARK: - Permission Manifest

/// Describes the permissions a tool requires and their justification.
public struct PermissionManifest: Sendable {
    /// Human-readable justification shown to the user.
    public let justification: String
    /// iOS usage description key (e.g. NSMicrophoneUsageDescription).
    public let usageDescriptionKey: String?
    /// Whether the permission is optional (tool can degrade gracefully).
    public let isOptional: Bool

    public init(justification: String, usageDescriptionKey: String? = nil, isOptional: Bool = false) {
        self.justification = justification
        self.usageDescriptionKey = usageDescriptionKey
        self.isOptional = isOptional
    }
}

// MARK: - Tool Input/Output

public struct ToolInput: Codable, Sendable {
    public var parameters: [String: AnyCodable] = [:]
    public init() {}
    public init(_ parameters: [String: AnyCodable]) { self.parameters = parameters }
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        parameters = try container.decodeIfPresent([String: AnyCodable].self, forKey: .parameters) ?? [:]
    }
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(parameters, forKey: .parameters)
    }
    private enum CodingKeys: String, CodingKey { case parameters }
}

/// Typed output for a tool. Subclass for specific tools.
public struct ToolOutput: Codable, Sendable {
    public var result: [String: AnyCodable] = [:]
    public var metadata: [String: AnyCodable] = [:]
    public init() {}
    public init(_ result: [String: AnyCodable]) { self.result = result }
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        result = try container.decodeIfPresent([String: AnyCodable].self, forKey: .result) ?? [:]
        metadata = try container.decodeIfPresent([String: AnyCodable].self, forKey: .metadata) ?? [:]
    }
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(result, forKey: .result)
        try container.encode(metadata, forKey: .metadata)
    }
    private enum CodingKeys: String, CodingKey { case result, metadata }
}

// MARK: - Tool Result

/// Result of a tool execution, including audit metadata.
public struct ToolExecutionResult: Sendable {
    public let toolId: String
    public let invocationId: UUID
    public let success: Bool
    public let output: ToolOutput?
    public let error: String?
    public let startedAt: Date
    public let completedAt: Date
    public let durationMs: Double
    public let capabilitiesRequired: ToolCapability
    public let permissionsGranted: [String: Bool]

    public init(
        toolId: String,
        invocationId: UUID = UUID(),
        success: Bool,
        output: ToolOutput? = nil,
        error: String? = nil,
        startedAt: Date = Date(),
        completedAt: Date = Date(),
        durationMs: Double = 0,
        capabilitiesRequired: ToolCapability = [],
        permissionsGranted: [String: Bool] = [:]
    ) {
        self.toolId = toolId
        self.invocationId = invocationId
        self.success = success
        self.output = output
        self.error = error
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.durationMs = completedAt.timeIntervalSince(startedAt) * 1000
        self.capabilitiesRequired = capabilitiesRequired
        self.permissionsGranted = permissionsGranted
    }
}

// MARK: - Tool Protocol

/// Every JARVIS tool conforms to this protocol.
@preconcurrency
public protocol JARVISTool: Sendable {
    /// Default initializer used by the registry to instantiate tools lazily.
    init()
    /// Unique tool identifier (reverse-DNS style).
    static var toolId: String { get }
    /// Human-readable tool name.
    static var toolName: String { get }
    /// Human-readable description.
    static var toolDescription: String { get }
    /// Version of this tool implementation.
    static var toolVersion: String { get }
    /// Capabilities required to execute this tool.
    static var requiredCapabilities: ToolCapability { get }
    /// Permission manifest describing required permissions.
    static var permissionManifest: PermissionManifest { get }
    /// Maximum execution timeout in seconds.
    static var maxTimeoutSeconds: TimeInterval { get }
    /// Whether the tool can be cancelled mid-execution.
    static var supportsCancellation: Bool { get }
    /// Whether the tool works offline (no network required).
    static var worksOffline: Bool { get }

    /// Execute the tool with the given input.
    /// - Parameter input: Typed tool input.
    /// - Returns: Tool execution result.
    func execute(_ input: ToolInput) async -> ToolExecutionResult

    /// Validate input before execution. Returns nil if valid, error string if invalid.
    func validateInput(_ input: ToolInput) -> String?

    /// Get the input schema as a JSON-serializable dictionary (for UI/tooling).
    func inputSchema() -> [String: AnyCodable]

    /// Get the output schema as a JSON-serializable dictionary.
    func outputSchema() -> [String: AnyCodable]
}

// MARK: - Tool Registry Entry

/// Metadata about a registered tool (for discovery and UI).
public struct ToolRegistryEntry: Codable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let description: String
    public let version: String
    public let requiredCapabilities: ToolCapability
    public let permissionJustification: String
    public let maxTimeoutSeconds: TimeInterval
    public let supportsCancellation: Bool
    public let worksOffline: Bool
    public let inputSchema: [String: AnyCodable]
    public let outputSchema: [String: AnyCodable]

    public init(tool: any JARVISTool) {
        self.id = type(of: tool).toolId
        self.name = type(of: tool).toolName
        self.description = type(of: tool).toolDescription
        self.version = type(of: tool).toolVersion
        self.requiredCapabilities = type(of: tool).requiredCapabilities
        self.permissionJustification = type(of: tool).permissionManifest.justification
        self.maxTimeoutSeconds = type(of: tool).maxTimeoutSeconds
        self.supportsCancellation = type(of: tool).supportsCancellation
        self.worksOffline = type(of: tool).worksOffline
        self.inputSchema = tool.inputSchema()
        self.outputSchema = tool.outputSchema()
    }
}

// MARK: - Tool Audit Record

/// Immutable audit record of a tool execution.
public struct ToolAuditRecord: Codable, Sendable, Identifiable {
    public let id: UUID
    public let toolId: String
    public let toolName: String
    public let invocationId: UUID
    public let success: Bool
    public let error: String?
    public let durationMs: Double
    public let timestamp: Date
    public let capabilitiesRequired: ToolCapability
    public let permissionsGranted: [String: Bool]

    public init(
        toolId: String,
        toolName: String,
        invocationId: UUID,
        success: Bool,
        error: String?,
        durationMs: Double,
        timestamp: Date,
        capabilitiesRequired: ToolCapability,
        permissionsGranted: [String: Bool]
    ) {
        self.id = invocationId
        self.toolId = toolId
        self.toolName = toolName
        self.invocationId = invocationId
        self.success = success
        self.error = error
        self.durationMs = durationMs
        self.timestamp = timestamp
        self.capabilitiesRequired = capabilitiesRequired
        self.permissionsGranted = permissionsGranted
    }

    public init(result: ToolExecutionResult, toolName: String = "") {
        self.id = result.invocationId
        self.toolId = result.toolId
        self.toolName = toolName
        self.invocationId = result.invocationId
        self.success = result.success
        self.error = result.error
        self.durationMs = result.durationMs
        self.timestamp = result.completedAt
        self.capabilitiesRequired = result.capabilitiesRequired
        self.permissionsGranted = result.permissionsGranted
    }
}

// MARK: - Tool Test Result

/// Result of running a tool's self-test suite.
public struct ToolTestResult: Codable, Sendable {
    public let toolId: String
    public let testName: String
    public let passed: Bool
    public let error: String?
    public let durationMs: Double
    public let timestamp: Date

    public init(toolId: String, testName: String, passed: Bool, error: String? = nil, durationMs: Double = 0) {
        self.toolId = toolId
        self.testName = testName
        self.passed = passed
        self.error = error
        self.durationMs = durationMs
        self.timestamp = Date()
    }
}

// MARK: - Tool Test Suite Protocol

/// Every tool should provide a test suite for self-verification.
public protocol JARVISToolTestSuite: Sendable {
    associatedtype Tool: JARVISTool
    static var toolType: Tool.Type { get }
    static var testCases: [JARVISToolTestCase] { get }

    static func runAllTests(tool: Tool) async -> [ToolTestResult]
}

public struct JARVISToolTestCase: Sendable {
    public let name: String
    public let input: ToolInput
    public let expectedSuccess: Bool
    public let maxDurationSeconds: TimeInterval

    public init(name: String, input: ToolInput, expectedSuccess: Bool = true, maxDurationSeconds: TimeInterval = 5.0) {
        self.name = name
        self.input = input
        self.expectedSuccess = expectedSuccess
        self.maxDurationSeconds = maxDurationSeconds
    }
}

// MARK: - Tool Manager (Registry + Executor)

/// Central registry and execution manager for JARVIS tools.
@MainActor
public final class JARVISToolManager: ObservableObject, Sendable {
    public static let shared = JARVISToolManager()

    /// All registered tools.
    @Published public var registeredTools: [ToolRegistryEntry] = []

    /// Audit trail of all tool executions.
    @Published public var auditLog: [ToolAuditRecord] = []

    /// Currently executing tool invocations.
    @Published public var activeExecutions: [UUID: ToolExecutionResult] = [:]

    private var toolInstances: [String: any JARVISTool] = [:]
    private var executionLock = NSLock()

    private init() {}

    /// Register a tool type. The tool is instantiated lazily on first execution.
    public func register<T: JARVISTool>(_ toolType: T.Type) {
        let id = toolType.toolId
        guard toolInstances[id] == nil else { return }
        let instance = toolType.init()
        toolInstances[id] = instance
        registeredTools.append(ToolRegistryEntry(tool: instance))
        registeredTools.sort { $0.name < $1.name }
    }

    /// Register multiple tool types at once.
    public func registerAll<T: JARVISTool>(_ types: [T.Type]) {
        for type in types { register(type) }
    }

    /// Get a registered tool instance by ID.
    public func tool(for id: String) -> (any JARVISTool)? {
        return toolInstances[id]
    }

    /// Execute a registered tool by ID.
    /// - Parameters:
    ///   - toolId: The unique tool identifier.
    ///   - input: Typed tool input.
    ///   - permissionsGranted: Map of permission key to granted status.
    /// - Returns: Tool execution result.
    public func execute(
        toolId: String,
        input: ToolInput,
        permissionsGranted: [String: Bool] = [:]
    ) async -> ToolExecutionResult {
        guard let tool = toolInstances[toolId] else {
            return ToolExecutionResult(
                toolId: toolId,
                success: false,
                error: "Tool not registered: \(toolId)",
                capabilitiesRequired: [],
                permissionsGranted: permissionsGranted
            )
        }

        let type = type(of: tool)
        let startTime = Date()
        let invocationId = UUID()

        // Validate input
        if let validationError = tool.validateInput(input) {
            let result = ToolExecutionResult(
                toolId: toolId,
                invocationId: invocationId,
                success: false,
                error: validationError,
                startedAt: startTime,
                completedAt: Date(),
                durationMs: Date().timeIntervalSince(startTime) * 1000,
                capabilitiesRequired: type.requiredCapabilities,
                permissionsGranted: permissionsGranted
            )
            recordAudit(result, toolName: type.toolName)
            return result
        }

        // Execute with timeout (a timed-out execution is cancelled by the task group).
        let executionResult = await withTimeout(seconds: type.maxTimeoutSeconds) {
            await tool.execute(input)
        }

        let finalResult: ToolExecutionResult
        if let executionResult {
            // Override permissions with the actual granted set
            finalResult = ToolExecutionResult(
                toolId: executionResult.toolId,
                invocationId: executionResult.invocationId,
                success: executionResult.success,
                output: executionResult.output,
                error: executionResult.error,
                startedAt: executionResult.startedAt,
                completedAt: executionResult.completedAt,
                durationMs: executionResult.durationMs,
                capabilitiesRequired: executionResult.capabilitiesRequired,
                permissionsGranted: permissionsGranted
            )
        } else {
            finalResult = ToolExecutionResult(
                toolId: toolId,
                invocationId: invocationId,
                success: false,
                error: "Tool execution timed out after \(type.maxTimeoutSeconds)s",
                startedAt: startTime,
                completedAt: Date(),
                durationMs: Date().timeIntervalSince(startTime) * 1000,
                capabilitiesRequired: type.requiredCapabilities,
                permissionsGranted: permissionsGranted
            )
        }

        recordAudit(finalResult, toolName: type.toolName)
        return finalResult
    }

    /// Record an execution result to the audit log.
    private func recordAudit(_ result: ToolExecutionResult, toolName: String) {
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
        auditLog.append(record)
        // Keep only the last 1000 entries
        if auditLog.count > 1000 {
            auditLog = Array(auditLog.suffix(1000))
        }
    }

    /// Run the self-test suite for a registered tool.
    public func runTests<S: JARVISToolTestSuite>(for toolId: String, testSuite: S.Type) async -> [ToolTestResult] {
        guard let registered = toolInstances[toolId] else {
            return [ToolTestResult(toolId: toolId, testName: "tool_not_registered", passed: false, error: "Tool not registered")]
        }
        guard let tool = registered as? S.Tool else {
            return [ToolTestResult(toolId: toolId, testName: "tool_type_mismatch", passed: false,
                                   error: "Registered tool does not match test suite type")]
        }
        return await S.runAllTests(tool: tool)
    }

    /// Clear the audit log.
    public func clearAuditLog() {
        auditLog.removeAll()
    }

    /// Get audit entries for a specific tool.
    public func auditLog(for toolId: String) -> [ToolAuditRecord] {
        return auditLog.filter { $0.toolId == toolId }
    }
}

// MARK: - Timeout Helper

/// Run `operation` and return its value, or `nil` if it does not finish within
/// `seconds`. The losing task group child is cancelled when the timeout wins.
private func withTimeout<T: Sendable>(
    seconds: TimeInterval,
    operation: @escaping @Sendable () async -> T
) async -> T? {
    await withTaskGroup(of: T?.self) { group in
        group.addTask {
            await operation()
        }
        group.addTask {
            let clamped = max(0.05, seconds)
            try? await Task.sleep(nanoseconds: UInt64(clamped * 1_000_000_000))
            return nil
        }
        let first = await group.next() ?? nil
        group.cancelAll()
        return first
    }
}
