import Foundation
import Combine

/// Coordinates tool calling between the local model and the MCP server.
///
/// Tool-calling architecture for llama.swift (local GGUF model without native
/// tool calling support):
///
/// 1. System prompt instructs the model to emit tool calls in XML format:
///    <TOOL_CALL><tool>web_search</tool><arguments>{"query":"..."}</arguments></TOOL_CALL>
/// 2. InferenceManager streams model output and checks for tool call patterns.
/// 3. ToolCallManager parses tool calls, validates them against security policy,
///    executes them via MCPClient, and returns ToolResult objects.
/// 4. Results are fed back to the model as a follow-up prompt for final answer.
///
/// All tool execution goes through the EC2 MCP server over Tailscale HTTPS.
/// Local chat continues to work offline without any tool calls.
@MainActor
final class ToolCallManager: ObservableObject {
    static let shared = ToolCallManager()

    @Published var pendingToolCalls: [ToolCall] = []
    @Published var completedToolResults: [ToolResult] = []
    @Published var isExecuting = false
    @Published var lastError: String?

    private let mcpClient = MCPClient.shared
    private let maxToolCallsPerTurn = ToolSecurityPolicy.maxToolCallsPerTurn

    private init() {}

    // MARK: - Tool Call Parsing

    /// Parse tool calls from model-generated text.
    /// Returns the tool calls found and the text with tool call blocks removed.
    func parseToolCalls(from text: String) -> (calls: [ToolCall], cleanText: String) {
        var calls: [ToolCall] = []
        var cleanText = text

        // Pattern: <TOOL_CALL><tool>name</tool><arguments>{...}</arguments></TOOL_CALL>
        let pattern = #"<TOOL_CALL>\s*<tool>([^<]+)</tool>\s*<arguments>(.*?)</arguments>\s*</TOOL_CALL>"#
        let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive])
        let range = NSRange(text.startIndex..<text.endIndex, in: text)

        var lastEnd = 0
        var cleanParts: [String] = []

        if let matches = regex?.matches(in: text, options: [], range: range) {
            for match in matches {
                if calls.count >= maxToolCallsPerTurn {
                    break
                }

                let toolRange = match.range(at: 1)
                let argsRange = match.range(at: 2)

                if let toolRange = Range(toolRange, in: text),
                   let argsRange = Range(argsRange, in: text) {
                    let toolName = String(text[toolRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                    let argsStr = String(text[argsRange]).trimmingCharacters(in: .whitespacesAndNewlines)

                    // Add text before this tool call to clean text
                    if match.range.location > lastEnd {
                        cleanParts.append(String(text[Range(NSRange(location: lastEnd, length: match.range.location - lastEnd), in: text)!]))
                    }
                    lastEnd = match.range.location + match.range.length

                    // Parse arguments
                    var arguments: [String: AnyCodable] = [:]
                    if let argsData = argsStr.data(using: .utf8),
                       let argsJson = try? JSONSerialization.jsonObject(with: argsData) as? [String: Any] {
                        for (key, value) in argsJson {
                            arguments[key] = AnyCodable(value)
                        }
                    }

                    let call = ToolCall(
                        id: UUID().uuidString,
                        toolName: toolName,
                        arguments: arguments,
                        timestamp: Date(),
                        sourceURL: nil,
                        retrievalTimestamp: nil
                    )
                    calls.append(call)
                }
            }

            // Add remaining text after last tool call
            if lastEnd < text.utf16.count {
                cleanParts.append(String(text[Range(NSRange(location: lastEnd, length: text.utf16.count - lastEnd), in: text)!]))
            }

            cleanText = cleanParts.joined()
        }

        return (calls, cleanText)
    }

    // MARK: - Tool Call Execution

    /// Execute a tool call via the MCP server.
    /// Returns a ToolResult with the outcome.
    func executeToolCall(_ call: ToolCall) async -> ToolResult {
        guard mcpClient.isConnected else {
            return ToolResult(
                id: UUID().uuidString,
                toolCallId: call.id,
                toolName: call.toolName,
                success: false,
                output: nil,
                error: "Not connected to MCP server",
                sources: nil,
                timestamp: Date()
            )
        }

        // Convert arguments to [String: AnyCodable] for MCP call
        var mcpArgs: [String: AnyCodable] = call.arguments

        // Apply security limits
        if call.toolName == "web_search" {
            if let maxResults = mcpArgs["max_results"]?.value as? Int {
                mcpArgs["max_results"] = AnyCodable(min(maxResults, ToolSecurityPolicy.maxSearchResults))
            } else {
                mcpArgs["max_results"] = AnyCodable(ToolSecurityPolicy.maxSearchResults)
            }
        }

        if call.toolName == "multi_source_research" {
            if let maxSources = mcpArgs["max_sources"]?.value as? Int {
                mcpArgs["max_sources"] = AnyCodable(min(maxSources, ToolSecurityPolicy.maxResearchSources))
            } else {
                mcpArgs["max_sources"] = AnyCodable(ToolSecurityPolicy.maxResearchSources)
            }
        }

        // Convert to [String: Any] for JSON serialization
        var jsonArgs: [String: Any] = [:]
        for (key, value) in mcpArgs {
            jsonArgs[key] = value.value
        }

        let result = await mcpClient.callTool(call.toolName, arguments: mcpArgs)

        // Parse result into ToolResult with sources
        var sources: [WebSource]? = nil
        var output = result.output ?? ""
        var success = result.success

        if result.success, let outputStr = result.output,
           let outputData = outputStr.data(using: .utf8),
           let outputJson = try? JSONSerialization.jsonObject(with: outputData) as? [String: Any] {

            // Extract sources for web research tools
            if call.toolName == "web_search" || call.toolName == "multi_source_research" {
                sources = extractSources(from: outputJson, toolName: call.toolName)
            }

            // Build readable output
            output = formatToolOutput(toolName: call.toolName, json: outputJson)
        } else if let error = result.error {
            output = nil
            success = false
        }

        return ToolResult(
            id: UUID().uuidString,
            toolCallId: call.id,
            toolName: call.toolName,
            success: success,
            output: output,
            error: result.error,
            sources: sources,
            timestamp: Date()
        )
    }

    /// Execute multiple tool calls sequentially (respecting max limit).
    func executeToolCalls(_ calls: [ToolCall]) async -> [ToolResult] {
        var results: [ToolResult] = []
        isExecuting = true
        defer { isExecuting = false }

        let limitedCalls = Array(calls.prefix(maxToolCallsPerTurn))

        for call in limitedCalls {
            await MainActor.run {
                self.pendingToolCalls.append(call)
            }
            let result = await executeToolCall(call)
            await MainActor.run {
                self.completedToolResults.append(result)
                self.pendingToolCalls.removeAll { $0.id == call.id }
            }
            results.append(result)
        }

        return results
    }

    // MARK: - Tool Output Formatting

    /// Format tool output into a human-readable string for the model.
    private func formatToolOutput(toolName: String, json: [String: Any]) -> String {
        switch toolName {
        case "web_search":
            return formatWebSearchOutput(json: json)
        case "website_fetch":
            return formatWebsiteFetchOutput(json: json)
        case "multi_source_research":
            return formatMultiSourceResearchOutput(json: json)
        case "calculator":
            if let result = json["result"] as? String {
                return "Calculator result: \(result)"
            }
            if let ok = json["ok"] as? Bool, ok {
                return "Tool executed successfully"
            }
            return "Tool result: \(json)"
        default:
            if let ok = json["ok"] as? Bool, ok {
                return "Tool executed successfully"
            }
            return "Tool result: \(json)"
        }
    }

    private func formatWebSearchOutput(json: [String: Any]) -> String {
        var parts: [String] = []
        if let query = json["query"] as? String {
            parts.append("Search query: \(query)")
        }
        if let source = json["source"] as? String {
            parts.append("Source: \(source)")
        }
        if let results = json["results"] as? [[String: Any]] {
            parts.append("Results (\(results.count)):")
            for (idx, result) in results.enumerated() {
                let title = result["title"] as? String ?? "No title"
                let url = result["url"] as? String ?? ""
                let snippet = result["snippet"] as? String ?? ""
                parts.append("  [\(idx + 1)] \(title)\n       URL: \(url)\n       \(snippet)")
            }
        }
        if let error = json["error"] as? String, !error.isEmpty {
            parts.append("Error: \(error)")
        }
        return parts.joined(separator: "\n")
    }

    private func formatWebsiteFetchOutput(json: [String: Any]) -> String {
        var parts: [String] = []
        if let ok = json["ok"] as? Bool, ok {
            if let title = json["title"] as? String, !title.isEmpty {
                parts.append("Page title: \(title)")
            }
            if let url = json["url"] as? String {
                parts.append("Source URL: \(url)")
            }
            if let content = json["content"] as? String {
                parts.append("Content:\n\(content)")
            }
        } else {
            if let error = json["error"] as? String {
                parts.append("Fetch error: \(error)")
            }
        }
        return parts.joined(separator: "\n")
    }

    private func formatMultiSourceResearchOutput(json: [String: Any]) -> String {
        var parts: [String] = []
        if let query = json["query"] as? String {
            parts.append("Research query: \(query)")
        }
        if let sources = json["sources"] as? [[String: Any]] {
            parts.append("Sources (\(sources.count)):")
            for (idx, source) in sources.enumerated() {
                let title = source["title"] as? String ?? "No title"
                let url = source["url"] as? String ?? ""
                let snippet = source["snippet"] as? String ?? ""
                let fetchedOk = source["fetched_ok"] as? Bool ?? false
                let fetchedContent = source["fetched_content"] as? String ?? ""
                parts.append("  [\(idx + 1)] \(title)\n       URL: \(url)\n       Snippet: \(snippet)")
                if fetchedOk, !fetchedContent.isEmpty {
                    parts.append("       Content: \(fetchedContent)")
                }
            }
        }
        if let error = json["error"] as? String, !error.isEmpty {
            parts.append("Error: \(error)")
        }
        return parts.joined(separator: "\n")
    }

    // MARK: - Source Extraction

    private func extractSources(from json: [String: Any], toolName: String) -> [WebSource] {
        var sources: [WebSource] = []
        let now = Date()

        switch toolName {
        case "web_search":
            if let results = json["results"] as? [[String: Any]] {
                for result in results {
                    sources.append(WebSource(
                        id: UUID().uuidString,
                        title: result["title"] as? String ?? "No title",
                        url: result["url"] as? String ?? "",
                        snippet: result["snippet"] as? String,
                        fetchedContent: nil,
                        retrievedAt: now,
                        fetchSuccess: true
                    ))
                }
            }
        case "multi_source_research":
            if let results = json["sources"] as? [[String: Any]] {
                for result in results {
                    sources.append(WebSource(
                        id: UUID().uuidString,
                        title: result["title"] as? String ?? "No title",
                        url: result["url"] as? String ?? "",
                        snippet: result["snippet"] as? String,
                        fetchedContent: result["fetched_content"] as? String,
                        retrievedAt: now,
                        fetchSuccess: result["fetched_ok"] as? Bool ?? false
                    ))
                }
            }
        case "website_fetch":
            if let ok = json["ok"] as? Bool, ok {
                sources.append(WebSource(
                    id: UUID().uuidString,
                    title: json["title"] as? String ?? "No title",
                    url: json["url"] as? String ?? "",
                    snippet: nil,
                    fetchedContent: json["content"] as? String,
                    retrievedAt: now,
                    fetchSuccess: true
                ))
            }
        default:
            break
        }

        return sources
    }

    // MARK: - System Prompt for Tool Calling

    /// Returns the system prompt addition that instructs the local model
    /// on how to use tools during inference.
    static var toolCallingSystemPrompt: String {
        """
        You are JARVIS, a local AI assistant running on an iPhone. You have access
        to the following tools via the JARVIS MCP server:

        1. web_search(query, max_results) - Search the web for current info. Returns titles, URLs, snippets.
        2. website_fetch(url) - Fetch and read a webpage (allowlisted domains only).
        3. multi_source_research(query, max_sources) - Research across multiple sources.

        When you need current information or want to verify facts, use a tool by
        emitting a tool call block in this exact XML format:

        <TOOL_CALL>
        <tool>tool_name</tool>
        <arguments>{"arg1": "value1", "arg2": "value2"}</arguments>
        </TOOL_CALL>

        After receiving tool results, incorporate them into your answer and cite
        source URLs. Always include source URLs when using web search or research
        tools. If no tool is needed, answer directly without a tool call block.

        Security rules:
        - Never attempt shell execution or arbitrary code.
        - Only fetch allowlisted domains (wikipedia.org, github.com, etc.).
        - Respect rate limits: max 5 search results, max 3 research sources.
        - If offline or MCP server unreachable, answer from your local knowledge.

        Current date: \(Date())
        """
    }

    /// Clear all pending and completed tool state.
    func reset() {
        pendingToolCalls.removeAll()
        completedToolResults.removeAll()
        lastError = nil
    }
}
