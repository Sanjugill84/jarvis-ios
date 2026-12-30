//
//  ToolCallManager.swift
//  JARVISApp
//
//  Tool calling infrastructure for the local GGUF model.
//  Parses tool call requests from model output and executes them via MCP.
//

import Foundation
import Combine
import CoreFoundation

/// A tool call requested by the model during inference.
public struct ToolCall: Identifiable, Codable {
    public let id: String
    public let toolName: String
    public let arguments: [String: AnyCodable]
    public let timestamp: Date
    public let sourceURL: String?
    public let retrievalTimestamp: Date?

    public init(id: String = UUID().uuidString,
                toolName: String,
                arguments: [String: AnyCodable],
                timestamp: Date = Date(),
                sourceURL: String? = nil,
                retrievalTimestamp: Date? = nil) {
        self.id = id
        self.toolName = toolName
        self.arguments = arguments
        self.timestamp = timestamp
        self.sourceURL = sourceURL
        self.retrievalTimestamp = retrievalTimestamp
    }
}

/// Result of a tool call execution.
public struct ToolResult: Identifiable, Codable {
    public let id: String
    public let toolCallId: String
    public let toolName: String
    public let success: Bool
    public let output: String?
    public let error: String?
    public let sources: [WebSource]?
    public let timestamp: Date

    public init(id: String = UUID().uuidString,
                toolCallId: String,
                toolName: String,
                success: Bool,
                output: String?,
                error: String?,
                sources: [WebSource]? = nil,
                timestamp: Date = Date()) {
        self.id = id
        self.toolCallId = toolCallId
        self.toolName = toolName
        self.success = success
        self.output = output
        self.error = error
        self.sources = sources
        self.timestamp = timestamp
    }
}

/// A web source retrieved during a tool call.
public struct WebSource: Identifiable, Codable {
    public let id: String
    public let title: String
    public let url: String
    public let snippet: String?
    public let fetchedContent: String?
    public let retrievedAt: Date
    public let fetchSuccess: Bool

    public init(id: String = UUID().uuidString,
                title: String,
                url: String,
                snippet: String? = nil,
                fetchedContent: String? = nil,
                retrievedAt: Date = Date(),
                fetchSuccess: Bool = false) {
        self.id = id
        self.title = title
        self.url = url
        self.snippet = snippet
        self.fetchedContent = fetchedContent
        self.retrievedAt = retrievedAt
        self.fetchSuccess = fetchSuccess
    }
}

/// Coordinates tool call parsing and execution.
@MainActor
public final class ToolCallManager: ObservableObject {
    public static let shared = ToolCallManager()

    /// Build instructions from tools actually advertised by the connected MCP server.
    @MainActor
    static func toolCallingSystemPrompt(availableTools: [MCPTool]) -> String {
        guard !availableTools.isEmpty else { return "" }

        let toolDescriptions = availableTools.map { tool -> String in
            let schemaValue = tool.inputSchema.mapValues { $0.value }
            let schemaData = try? JSONSerialization.data(withJSONObject: schemaValue, options: [.sortedKeys])
            let schemaText = schemaData.flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
            return "- \(tool.name): \(tool.description) Input schema: \(schemaText)"
        }.joined(separator: "\n")

        return """
        You can call the following tools exposed by the connected JARVIS MCP server.

        To call a tool, emit exactly this block:
        <TOOL_CALL>
        <tool>exact_tool_name</tool>
        <arguments>{"argument":"value"}</arguments>
        </TOOL_CALL>

        Available tools:
        \(toolDescriptions)

        Rules:
        - Use only the exact tool names listed above. Never invent tools or parameters.
        - Arguments must be valid JSON and must match the listed input schema.
        - Do not claim an action completed until a successful tool result confirms it.
        - Read-only lookups may run automatically. Writes, external actions, and unknown tools are queued for user approval.
        - If a tool returns an error or is awaiting approval, explain that honestly.
        - Include source URLs returned by tools when they provide them.
        """
    }

    /// Model-proposed calls that need a person to approve before execution.
    @Published public private(set) var pendingApprovals: [ToolCall] = []

    /// Results from the current app session, including approval decisions.
    @Published public private(set) var completedToolResults: [ToolResult] = []
    private var approvingToolCallIDs: Set<String> = []

    /// Only explicitly read-shaped tools are eligible for automatic execution.
    /// Any write/action token wins over a read prefix (for example, get_and_delete).
    private let sideEffectTokens: Set<String> = [
        "write", "edit", "create", "start", "delete", "remove", "update", "upgrade",
        "install", "uninstall", "restart", "shutdown", "reboot", "exec", "execute",
        "shell", "command", "provision", "terminate", "purchase", "payment", "send",
        "publish", "transfer", "grant", "revoke", "run", "invoke", "apply", "commit",
        "merge", "deploy", "configure", "save", "set"
    ]

    private let safeReadPrefixes = [
        "read_", "get_", "list_", "search_", "fetch_", "query_", "lookup_",
        "describe_", "status_", "health_", "calculate_", "calculator"
    ]
    private let safeExactNames: Set<String> = ["ping", "whoami", "calculator"]
    private let maximumToolCallsPerTurn = 4

    private init() {}

    private func advertisedTool(named name: String) -> MCPTool? {
        MCPClient.shared.availableTools.first { $0.name == name }
    }

    /// Unknown or unadvertised tools are never considered safe.
    public func requiresApproval(for toolName: String) -> Bool {
        guard advertisedTool(named: toolName) != nil else { return true }

        let normalized = toolName.lowercased()
        let tokens = Set(normalized.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        if !tokens.isDisjoint(with: sideEffectTokens) {
            return true
        }

        if safeExactNames.contains(normalized) {
            return false
        }
        return !safeReadPrefixes.contains(where: { normalized.hasPrefix($0) })
    }

    /// Check the required and additionalProperties portions of an advertised JSON schema.
    private func argumentValidationError(_ arguments: [String: AnyCodable], for tool: MCPTool) -> String? {
        let schema = tool.inputSchema.mapValues { $0.value }
        let required = schema["required"] as? [String] ?? []
        let missing = required.filter { arguments[$0] == nil }
        if !missing.isEmpty {
            return "Missing required argument(s): \(missing.joined(separator: ", "))."
        }

        let properties = schema["properties"] as? [String: Any] ?? [:]
        if schema["additionalProperties"] as? Bool == false {
            let unknown = arguments.keys.filter { properties[$0] == nil }
            if !unknown.isEmpty {
                return "Unknown argument(s): \(unknown.sorted().joined(separator: ", "))."
            }
        }

        for (key, argument) in arguments {
            guard let propertySchema = properties[key] as? [String: Any] else { continue }
            if let expectedType = propertySchema["type"] as? String,
               !Self.matchesJSONType(argument.value, expectedType: expectedType) {
                return "Argument '\(key)' must be of JSON type '\(expectedType)'."
            }
            if let allowedValues = propertySchema["enum"] as? [Any],
               !allowedValues.contains(where: { Self.jsonValuesEqual($0, argument.value) }) {
                return "Argument '\(key)' is not one of the schema's allowed values."
            }
        }
        return nil
    }

    private static func matchesJSONType(_ value: Any, expectedType: String) -> Bool {
        switch expectedType {
        case "string":
            return value is String
        case "boolean":
            guard let number = value as? NSNumber else { return value is Bool }
            return CFGetTypeID(number) == CFBooleanGetTypeID()
        case "integer":
            guard let number = value as? NSNumber,
                  CFGetTypeID(number) != CFBooleanGetTypeID() else { return false }
            let encoding = String(cString: number.objCType)
            return !["f", "d"].contains(encoding)
        case "number":
            guard let number = value as? NSNumber else { return false }
            return CFGetTypeID(number) != CFBooleanGetTypeID()
        case "object":
            return value is [String: Any] || value is [String: AnyCodable]
        case "array":
            return value is [Any] || value is [AnyCodable]
        case "null":
            return value is NSNull
        default:
            return true
        }
    }

    private static func jsonValuesEqual(_ lhs: Any, _ rhs: Any) -> Bool {
        if let left = lhs as? NSNumber, let right = rhs as? NSNumber {
            return CFGetTypeID(left) == CFGetTypeID(right) && left == right
        }
        if let left = lhs as? String, let right = rhs as? String {
            return left == right
        }
        return String(describing: lhs) == String(describing: rhs)
    }

    /// Parse tool calls from model-generated text.
    /// Looks for <TOOL_CALL>...</TOOL_CALL> XML blocks.
    /// - Parameter text: The model-generated text to parse.
    /// - Returns: Tuple of (parsed tool calls, clean text with tool call blocks removed).
    public func parseToolCalls(from text: String) -> (calls: [ToolCall], cleanText: String) {
        let pattern = #"<TOOL_CALL>\s*<tool>([^<]+)</tool>\s*<arguments>(.*?)</arguments>\s*</TOOL_CALL>"#
        guard let regex = try? NSRegularExpression(
            pattern: pattern,
            options: [.dotMatchesLineSeparators, .caseInsensitive]
        ) else {
            return ([], text)
        }

        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = regex.matches(in: text, options: [], range: range)
        var calls: [ToolCall] = []
        var cleanParts: [String] = []
        var cursor = text.startIndex

        for match in matches {
            guard let blockRange = Range(match.range, in: text),
                  let toolRange = Range(match.range(at: 1), in: text),
                  let argsRange = Range(match.range(at: 2), in: text) else {
                continue
            }

            if cursor < blockRange.lowerBound {
                cleanParts.append(String(text[cursor..<blockRange.lowerBound]))
            }

            let toolName = String(text[toolRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            let argsText = String(text[argsRange]).trimmingCharacters(in: .whitespacesAndNewlines)

            guard let argsData = argsText.data(using: .utf8),
                  let argsObject = try? JSONSerialization.jsonObject(with: argsData),
                  let argsJSON = argsObject as? [String: Any] else {
                // Keep malformed requests visible; never reinterpret them as empty arguments.
                cleanParts.append(String(text[blockRange]))
                cursor = blockRange.upperBound
                continue
            }

            var arguments: [String: AnyCodable] = [:]
            for (key, value) in argsJSON {
                arguments[key] = AnyCodable(value)
            }
            calls.append(ToolCall(toolName: toolName, arguments: arguments))
            cursor = blockRange.upperBound
        }

        if cursor < text.endIndex {
            cleanParts.append(String(text[cursor..<text.endIndex]))
        }
        return (calls, cleanParts.joined())
    }

    /// Execute tool calls via the MCP client.
    /// - Parameter calls: The tool calls to execute.
    /// - Returns: Array of tool results.
    public func executeToolCalls(_ calls: [ToolCall]) async -> [ToolResult] {
        var results: [ToolResult] = []

        for (index, call) in calls.enumerated() {
            if index >= maximumToolCallsPerTurn {
                let limited = ToolResult(
                    toolCallId: call.id,
                    toolName: call.toolName,
                    success: false,
                    output: nil,
                    error: "Per-turn tool budget reached (maximum \(maximumToolCallsPerTurn) calls)."
                )
                completedToolResults.append(limited)
                results.append(limited)
                continue
            }

            guard let tool = advertisedTool(named: call.toolName) else {
                let unknown = ToolResult(
                    toolCallId: call.id,
                    toolName: call.toolName,
                    success: false,
                    output: nil,
                    error: "This tool was not advertised by the connected MCP server; it was not executed."
                )
                completedToolResults.append(unknown)
                results.append(unknown)
                continue
            }

            if let validationError = argumentValidationError(call.arguments, for: tool) {
                let invalid = ToolResult(
                    toolCallId: call.id,
                    toolName: call.toolName,
                    success: false,
                    output: nil,
                    error: validationError
                )
                completedToolResults.append(invalid)
                results.append(invalid)
                continue
            }

            if requiresApproval(for: call.toolName) {
                if !pendingApprovals.contains(where: { $0.id == call.id }) {
                    pendingApprovals.append(call)
                }
                let waiting = ToolResult(
                    toolCallId: call.id,
                    toolName: call.toolName,
                    success: false,
                    output: "Queued for approval in Autonomous Lab.",
                    error: "This tool is not on the explicit read-only allowlist. Approve it before execution."
                )
                completedToolResults.append(waiting)
                results.append(waiting)
                continue
            }

            let result = await executeToolCall(call)
            completedToolResults.append(result)
            results.append(result)
        }

        return results
    }

    /// Approve and execute a queued call exactly once.
    @discardableResult
    public func approveToolCall(id: String) async -> ToolResult? {
        guard !approvingToolCallIDs.contains(id),
              let index = pendingApprovals.firstIndex(where: { $0.id == id }) else {
            return nil
        }

        let call = pendingApprovals.remove(at: index)
        approvingToolCallIDs.insert(id)
        defer { approvingToolCallIDs.remove(id) }

        let result: ToolResult
        if let tool = advertisedTool(named: call.toolName),
           let validationError = argumentValidationError(call.arguments, for: tool) {
            result = ToolResult(
                toolCallId: call.id,
                toolName: call.toolName,
                success: false,
                output: nil,
                error: "Approval cancelled because the advertised tool schema changed: \(validationError)"
            )
        } else if advertisedTool(named: call.toolName) == nil {
            result = ToolResult(
                toolCallId: call.id,
                toolName: call.toolName,
                success: false,
                output: nil,
                error: "Approval cancelled because this tool is no longer advertised by the MCP server."
            )
        } else if !MCPClient.shared.isConnected {
            result = ToolResult(
                toolCallId: call.id,
                toolName: call.toolName,
                success: false,
                output: nil,
                error: "Approval was recorded, but MCP is disconnected; no action was executed."
            )
        } else {
            result = await executeToolCall(call)
        }

        completedToolResults.append(result)
        return result
    }

    /// Reject a queued call without executing it.
    @discardableResult
    public func rejectToolCall(id: String) -> ToolResult? {
        guard let index = pendingApprovals.firstIndex(where: { $0.id == id }) else { return nil }
        let call = pendingApprovals.remove(at: index)
        let result = ToolResult(
            toolCallId: call.id,
            toolName: call.toolName,
            success: false,
            output: nil,
            error: "Rejected by the user."
        )
        completedToolResults.append(result)
        return result
    }

    /// Execute a single tool call.
    private func executeToolCall(_ call: ToolCall) async -> ToolResult {
        let result = await MCPClient.shared.callTool(call.toolName, arguments: call.arguments)

        return ToolResult(
            toolCallId: call.id,
            toolName: call.toolName,
            success: result.success,
            output: result.output,
            error: result.error
        )
    }

    /// Clear completed tool results (call between conversation turns).
    public func clearResults() {
        completedToolResults.removeAll()
    }
}
