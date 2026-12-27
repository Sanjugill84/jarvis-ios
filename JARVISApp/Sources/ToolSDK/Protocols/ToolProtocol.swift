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
public struct ToolCapability: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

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

/// Typed input for a tool. Subclass for specific tools.
public class ToolInput: Codable, Sendable {
    public var parameters: [String: AnyCodable] = [:]
    public init() {}
    public init(_ parameters: [String: AnyCodable]) { self.parameters = parameters }
    public required init(from decoder: Decoder) throws {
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
public class ToolOutput: Codable, Sendable {
    public var result: [String: AnyCodable] = [:]
    public var metadata: [String: AnyCodable] = [:]
    public init() {}
    public init(_ result: [String: AnyCodable]) { self.result = result }
    public required init(from decoder: Decoder) throws {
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
public struct ToolExecutionResult: Codable, Sendable {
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

// MARK: - AnyCodable (type erasure for Codable dictionaries)

public struct AnyCodable: Codable, Sendable {
    public let value: Any
    public init(_ value: Any) { self.value = value }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let str = try? container.decode(String.self, forKey: .value) {
            self.value = str
        } else if let int = try? container.decode(Int.self, forKey: .value) {
            self.value = int
        } else if let double = try? container.decode(Double.self, forKey: .value) {
            self.value = double
        } else if let bool = try? container.decode(Bool.self, forKey: .value) {
            self.value = bool
        } else if let array = try? container.decode([AnyCodable].self, forKey: .value) {
            self.value = array.map { $0.value }
        } else if let dict = try? container.decode([String: AnyCodable].self, forKey: .value) {
            self.value = dict.mapValues { $0.value }
        } else {
            self.value = ""
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if let str = value as? String {
            try container.encode(str, forKey: .value)
        } else if let int = value as? Int {
            try container.encode(int, forKey: .value)
        } else if let double = value as? Double {
            try container.encode(double, forKey: .value)
        } else if let bool = value as? Bool {
            try container.encode(bool, forKey: .value)
        } else if let array = value as? [Any] {
            try container.encode(array.map { AnyCodable($0) }, forKey: .value)
        } else if let dict = value as? [String: Any] {
            try container.encode(dict.mapValues { AnyCodable($0) }, forKey: .value)
        } else {
            try container.encodeNil(forKey: .value)
        }
    }

    private enum CodingKeys: String, CodingKey { case value }
}

// MARK: - Tool Protocol

/// Every JARVIS tool conforms to this protocol.
public protocol JARVISTool: Sendable {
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

    public init(result: ToolExecutionResult) {
        self.id = result.invocationId
        self.toolId = result.toolId
        self.toolName = ""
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
            recordAudit(result)
            return result
        }

        // Execute with timeout
        let result = await withTaskCancellationHandler {
            await withTimeout(seconds: type.maxTimeoutSeconds) {
                await tool.execute(input)
            }
        } onCancel: {
            // Tool was cancelled; mark the result accordingly
            let cancelledResult = ToolExecutionResult(
                toolId: toolId,
                invocationId: invocationId,
                success: false,
                error: "Tool execution cancelled",
                startedAt: startTime,
                completedAt: Date(),
                durationMs: Date().timeIntervalSince(startTime) * 1000,
                capabilitiesRequired: type.requiredCapabilities,
                permissionsGranted: permissionsGranted
            )
            recordAudit(cancelledResult)
        }

        var finalResult = result
        // Override permissions with the actual granted set
        finalResult = ToolExecutionResult(
            toolId: finalResult.toolId,
            invocationId: finalResult.invocationId,
            success: finalResult.success,
            output: finalResult.output,
            error: finalResult.error,
            startedAt: finalResult.startedAt,
            completedAt: finalResult.completedAt,
            durationMs: finalResult.durationMs,
            capabilitiesRequired: finalResult.capabilitiesRequired,
            permissionsGranted: permissionsGranted
        )

        recordAudit(finalResult)
        return finalResult
    }

    /// Record an execution result to the audit log.
    private func recordAudit(_ result: ToolExecutionResult) {
        let record = ToolAuditRecord(
            toolId: result.toolId,
            toolName: toolInstances[result.toolId]?.toolName ?? result.toolId,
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
    public func runTests(for toolId: String, testSuite: any JARVISToolTestSuite) async -> [ToolTestResult] {
        guard let tool = toolInstances[toolId] else {
            return [ToolTestResult(toolId: toolId, testName: "tool_not_registered", passed: false, error: "Tool not registered")]
        }
        return await testSuite.runAllTests(tool: tool as! testSuite.Tool.Type)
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

private func withTimeout(seconds: TimeInterval) async -> Never {
    let nanoseconds = UInt64(seconds * 1_000_000_000)
    try? await Task.sleep(nanoseconds: nanoseconds)
    fatalError("Timeout") // Should never reach; withTaskCancellationHandler handles cancellation
}

// Make JARVISToolManager conform to Sendable properly (all stored state is actor-isolated)
extension JARVISToolManager: Sendable {}
