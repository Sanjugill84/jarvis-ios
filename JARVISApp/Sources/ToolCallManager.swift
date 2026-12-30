//
//  ToolCallManager.swift
//  JARVISApp
//
//  Tool calling infrastructure for the local GGUF model.
//  Parses tool call requests from model output and executes them via MCP.
//

import Foundation
import Combine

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
    public static func toolCallingSystemPrompt(availableTools: [MCPTool]) -> String {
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

    private let approvalKeywords = [
        "write", "edit", "create", "start", "delete", "remove", "update", "upgrade", "install", "uninstall",
        "restart", "shutdown", "reboot", "exec", "shell", "command", "provision",
        "terminate", "purchase", "payment", "send", "publish", "transfer", "grant", "revoke",
        "run_task", "invoke", "apply", "commit", "merge", "deploy", "configure"
    ]

    /// Unknown tools are not assumed safe; only clear read/query operations auto-run.
    private let safeReadMarkers = [
        "read", "get", "list", "search", "fetch", "query", "lookup", "describe",
        "status", "health", "info", "calculate", "calculator", "ping", "whoami"
    ]

    private init() {}

    /// Writes and other side effects pause for approval; read/search tools can run autonomously.
    public func requiresApproval(for toolName: String) -> Bool {
        let normalized = toolName.lowercased()
        if approvalKeywords.contains(where: { normalized.contains($0) }) {
            return true
        }
        return !safeReadMarkers.contains(where: { normalized.contains($0) })
    }

    /// Parse tool calls from model-generated text.
    /// Looks for <TOOL_CALL>...</TOOL_CALL> XML blocks.
    /// - Parameter text: The model-generated text to parse.
    /// - Returns: Tuple of (parsed tool calls, clean text with tool call blocks removed).
    public func parseToolCalls(from text: String) -> (calls: [ToolCall], cleanText: String) {
        var calls: [ToolCall] = []
        var cleanText = text

        let pattern = #"<TOOL_CALL>\s*<tool>([^<]+)</tool>\s*<arguments>(.*?)</arguments>\s*</TOOL_CALL>"#
        let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive])
        let range = NSRange(text.startIndex..<text.endIndex, in: text)

        var lastEnd = text.startIndex
        var cleanParts: [String] = []

        if let matches = regex?.matches(in: text, options: [], range: range) {
            for match in matches {
                let toolRange = match.range(at: 1)
                let argsRange = match.range(at: 2)

                if let toolRange = Range(toolRange, in: text),
                   let argsRange = Range(argsRange, in: text) {
                    let toolName = String(text[toolRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                    let argsStr = String(text[argsRange]).trimmingCharacters(in: .whitespacesAndNewlines)

                    // Parse arguments JSON
                    var arguments: [String: AnyCodable] = [:]
                    if let argsData = argsStr.data(using: .utf8),
                       let argsJson = try? JSONSerialization.jsonObject(with: argsData) as? [String: Any] {
                        for (key, value) in argsJson {
                            arguments[key] = AnyCodable(value)
                        }
                    }

                    let call = ToolCall(
                        toolName: toolName,
                        arguments: arguments
                    )
                    calls.append(call)

                    // Add text before this tool call to clean parts
                    let endIdx = Range(match.range, in: text)?.lowerBound ?? text.endIndex
                    if lastEnd < endIdx {
                        let beforeMatch = text[lastEnd..<endIdx]
                        if !beforeMatch.isEmpty {
                            cleanParts.append(String(beforeMatch))
                        }
                    }
                    lastEnd = Range(match.range, in: text)?.upperBound ?? text.endIndex
                }
            }

            // Add remaining text after last match
            if lastEnd < text.endIndex {
                let afterMatch = text[lastEnd..<text.endIndex]
                cleanParts.append(String(afterMatch))
            }
        } else {
            cleanParts.append(text)
        }

        cleanText = cleanParts.joined()
        return (calls, cleanText)
    }

    /// Execute tool calls via the MCP client.
    /// - Parameter calls: The tool calls to execute.
    /// - Returns: Array of tool results.
    public func executeToolCalls(_ calls: [ToolCall]) async -> [ToolResult] {
        var results: [ToolResult] = []

        for call in calls {
            if requiresApproval(for: call.toolName) {
                if !pendingApprovals.contains(where: { $0.id == call.id }) {
                    pendingApprovals.append(call)
                }
                let waiting = ToolResult(
                    toolCallId: call.id,
                    toolName: call.toolName,
                    success: false,
                    output: "Queued for approval in Autonomous Lab.",
                    error: "This tool may change data or perform an external action. Approve it before execution."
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

    /// Approve and execute a queued call.
    @discardableResult
    public func approveToolCall(id: String) async -> ToolResult? {
        guard let index = pendingApprovals.firstIndex(where: { $0.id == id }) else { return nil }
        let call = pendingApprovals.remove(at: index)
        let result = await executeToolCall(call)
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
