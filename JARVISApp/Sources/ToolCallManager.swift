//
//  ToolCallManager.swift
//  JARVISApp
//
//  Tool calling infrastructure for the local GGUF model.
//  Parses tool call requests from model output and executes them via MCP.
//

import Foundation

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
public final class ToolCallManager {
    public static let shared = ToolCallManager()

    /// System prompt that instructs the model on how to request tool calls.
    public static func toolCallingSystemPrompt(for tools: [MCPTool]) -> String {
        MCPToolExecutionPolicy.systemPrompt(for: tools)
    }

    /// Completed tool call results from the current conversation turn.
    public var completedToolResults: [ToolResult] = []

    private init() {}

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
            let result = await executeToolCall(call)
            completedToolResults.append(result)
            results.append(result)
        }

        return results
    }

    /// Execute a single tool call.
    private func executeToolCall(_ call: ToolCall) async -> ToolResult {
        let discoveredTools = MCPClient.shared.availableTools
        guard let tool = discoveredTools.first(where: { $0.name == call.toolName }) else {
            return ToolResult(
                toolCallId: call.id,
                toolName: call.toolName,
                success: false,
                output: nil,
                error: "Tool is not present in the current MCP discovery list."
            )
        }

        guard MCPToolExecutionPolicy.isAutomaticTool(call.toolName) else {
            return ToolResult(
                toolCallId: call.id,
                toolName: call.toolName,
                success: false,
                output: nil,
                error: "Automatic execution is disabled for this tool. Review and run it manually from the MCP Tools screen."
            )
        }

        if let validationError = MCPToolExecutionPolicy.validationError(
            arguments: call.arguments,
            for: tool
        ) {
            return ToolResult(
                toolCallId: call.id,
                toolName: call.toolName,
                success: false,
                output: nil,
                error: validationError
            )
        }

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
