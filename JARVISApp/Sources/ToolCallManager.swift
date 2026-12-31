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
public struct ToolCall: Identifiable, Codable, Sendable {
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
public struct ToolResult: Identifiable, Codable, Sendable {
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
public struct WebSource: Identifiable, Codable, Sendable {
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
    /// - Parameter nativeQwenFormat: When true, request Qwen's native
    ///   `<tool_call><function=...><parameter=...>` format instead of the legacy XML block.
    @MainActor
    static func toolCallingSystemPrompt(availableTools: [MCPTool], nativeQwenFormat: Bool = false) -> String {
        guard !availableTools.isEmpty else { return "" }

        let toolDescriptions = availableTools.map { tool -> String in
            let schemaValue = tool.inputSchema.mapValues { $0.value }
            let schemaData = try? JSONSerialization.data(withJSONObject: schemaValue, options: [.sortedKeys])
            let schemaText = schemaData.flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
            return "- \(tool.name): \(tool.description) Input schema: \(schemaText)"
        }.joined(separator: "\n")

        if nativeQwenFormat {
            return """
            You can call tools exposed by the connected JARVIS MCP server.

            To call a tool, emit exactly one block and then stop:
            <tool_call>
            <function=exact_tool_name>
            <parameter=argument_name>
            argument_value
            </parameter>
            </function>
            </tool_call>

            Available tools:
            \(toolDescriptions)

            Rules:
            - Use only exact tool names listed above. Never invent tools or parameters.
            - Provide one <parameter=name> block per argument. Use plain text for strings and valid JSON for objects/lists/numbers.
            - Arguments must match the listed input schema.
            - Do not write any normal text inside or after the tool-call block. Wait for the tool result.
            - Never claim an action completed until a successful tool result confirms it.
            - Read-only lookups may run automatically. Writes, external actions, and unknown tools are queued for user approval.
            - If a tool returns an error or is awaiting approval, explain that honestly.
            - Include source URLs returned by tools when they provide them.
            """
        }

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

    // MARK: - Tool-call parsing

    /// Parse tool calls from model-generated text.
    /// Supports:
    /// - legacy `<TOOL_CALL><tool>name</tool><arguments>{...}</arguments></TOOL_CALL>`
    /// - JSON `<tool_call>{"name":"...","arguments":{...}}</tool_call>`
    /// - Qwen native `<tool_call><function=name><parameter=key>value</parameter></function></tool_call>`
    /// - legacy `[TOOL:name]...[/TOOL]`
    /// - Parameter text: The model-generated text to parse.
    /// - Returns: Tuple of (parsed tool calls, clean text with tool call blocks removed).
    public func parseToolCalls(from text: String) -> (calls: [ToolCall], cleanText: String) {
        var calls: [ToolCall] = []
        var working = text

        // 1. Legacy XML block
        let xmlResult = extractToolBlocks(
            in: working,
            pattern: #"<TOOL_CALL>\s*<tool>\s*([^<]+?)\s*</tool>\s*<arguments>(.*?)</arguments>\s*</TOOL_CALL>"#
        ) { match, ns in
            let name = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            let argsRaw = ns.substring(with: match.range(at: 2))
            return self.makeToolCall(name: name, arguments: self.decodeArguments(argsRaw))
        }
        calls.append(contentsOf: xmlResult.calls)
        working = xmlResult.clean

        // 2. JSON inside <tool_call> / <TOOL_CALL>
        let jsonResult = extractToolBlocks(
            in: working,
            pattern: #"<(?:TOOL_CALL|tool_call)>\s*(\{.*?\})\s*</(?:TOOL_CALL|tool_call)>"#
        ) { match, ns in
            self.parseJSONToolCall(ns.substring(with: match.range(at: 1)))
        }
        calls.append(contentsOf: jsonResult.calls)
        working = jsonResult.clean

        // 3. Qwen native function/parameter block
        let qwenResult = extractToolBlocks(
            in: working,
            pattern: #"<tool_call>\s*<function=([^>\s]+)>\s*(.*?)\s*</function>\s*</tool_call>"#
        ) { match, ns in
            let name = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            let body = ns.substring(with: match.range(at: 2))
            return self.makeToolCall(name: name, arguments: self.parseQwenParameters(body))
        }
        calls.append(contentsOf: qwenResult.calls)
        working = qwenResult.clean

        // 4. Legacy [TOOL:name]...[/TOOL] marker
        let legacyResult = extractToolBlocks(
            in: working,
            pattern: #"\[TOOL:([^\]\r\n]+)\](.*?)\[/TOOL\]"#
        ) { match, ns in
            let name = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            let argsRaw = ns.substring(with: match.range(at: 2))
            return self.makeToolCall(name: name, arguments: self.decodeArguments(argsRaw))
        }
        calls.append(contentsOf: legacyResult.calls)
        working = legacyResult.clean

        // Drop any unclosed tool-call opener so partial markup never leaks to chat.
        working = working.replacingOccurrences(
            of: #"(?is)<(?:tool_call|TOOL_CALL)[^>]*>.*$"#,
            with: "",
            options: .regularExpression
        )
        working = working.replacingOccurrences(
            of: #"(?is)\[TOOL:[^\]]*\].*$"#,
            with: "",
            options: .regularExpression
        )

        return (calls, working)
    }

    /// Finds all matches of one format, removes matched spans from the clean text,
    /// and parses calls in order. Malformed blocks are removed without executing.
    private func extractToolBlocks(
        in text: String,
        pattern: String,
        parse: (NSTextCheckingResult, NSString) -> ToolCall?
    ) -> (calls: [ToolCall], clean: String) {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return ([], text)
        }
        let ns = text as NSString
        guard ns.length > 0 else { return ([], text) }
        let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return ([], text) }

        var calls: [ToolCall] = []
        var clean = ""
        var cursor = 0
        for match in matches {
            if match.range.location < cursor { continue }
            if match.range.location > cursor {
                clean += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            }
            if let call = parse(match, ns) {
                calls.append(call)
            }
            cursor = match.range.location + match.range.length
        }
        if cursor < ns.length {
            clean += ns.substring(with: NSRange(location: cursor, length: ns.length - cursor))
        }
        return (calls, clean)
    }

    private func makeToolCall(name: String, arguments: [String: AnyCodable]?) -> ToolCall? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let arguments else { return nil }
        return ToolCall(toolName: trimmed, arguments: arguments)
    }

    private func decodeArguments(_ raw: String) -> [String: AnyCodable]? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return [:] }
        guard let data = trimmed.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }
        if let dict = object as? [String: Any] {
            return dict.mapValues { AnyCodable($0) }
        }
        // Some models double-encode arguments as a JSON string.
        if let string = object as? String,
           let innerData = string.data(using: .utf8),
           let innerObject = try? JSONSerialization.jsonObject(with: innerData),
           let innerDict = innerObject as? [String: Any] {
            return innerDict.mapValues { AnyCodable($0) }
        }
        return nil
    }

    private func parseJSONToolCall(_ jsonString: String) -> ToolCall? {
        guard let data = jsonString.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else {
            return nil
        }
        let rawName = (dict["name"] as? String)
            ?? (dict["tool"] as? String)
            ?? (dict["tool_name"] as? String)
            ?? ""
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let rawArguments = dict["arguments"] ?? dict["args"] ?? dict["parameters"] ?? dict["input"]
        return makeToolCall(name: name, arguments: normalizeArguments(rawArguments))
    }

    private func normalizeArguments(_ value: Any?) -> [String: AnyCodable] {
        guard let value else { return [:] }
        if let dict = value as? [String: Any] {
            return dict.mapValues { AnyCodable($0) }
        }
        if let string = value as? String {
            return decodeArguments(string) ?? [:]
        }
        return [:]
    }

    private func parseQwenParameters(_ body: String) -> [String: AnyCodable] {
        var arguments: [String: AnyCodable] = [:]
        let pattern = #"<parameter=([^>\s]+)>\s*(.*?)\s*</parameter>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else {
            return arguments
        }
        let ns = body as NSString
        let matches = regex.matches(in: body, options: [], range: NSRange(location: 0, length: ns.length))
        for match in matches {
            let key = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            let rawValue = ns.substring(with: match.range(at: 2))
            guard !key.isEmpty else { continue }
            arguments[key] = parseParameterValue(rawValue)
        }
        return arguments
    }

    private func parseParameterValue(_ raw: String) -> AnyCodable {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return AnyCodable("") }

        if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") || trimmed.hasPrefix("\"") {
            if let data = trimmed.data(using: .utf8),
               let object = try? JSONSerialization.jsonObject(with: data) {
                return AnyCodable(object)
            }
        }
        if trimmed == "true" { return AnyCodable(true) }
        if trimmed == "false" { return AnyCodable(false) }
        if let intValue = Int(trimmed), String(intValue) == trimmed {
            return AnyCodable(intValue)
        }
        if let doubleValue = Double(trimmed), trimmed.contains("."), String(doubleValue) == trimmed {
            return AnyCodable(doubleValue)
        }
        return AnyCodable(trimmed)
    }

    // MARK: - Execution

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
