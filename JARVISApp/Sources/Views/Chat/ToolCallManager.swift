//
//  ToolCallManager.swift
//  JARVISApp
//

import Foundation
import Combine

public struct DetectedToolCall: Identifiable, Sendable {
    public let id = UUID()
    public let name: String
    public let arguments: [String: String]
    public var status: ToolCallStatus
    public var result: String?
    public var error: String?
    public var startTime: Date
    public var endTime: Date?

    public init(name: String, arguments: [String: String], status: ToolCallStatus = .pending, result: String? = nil, error: String? = nil, startTime: Date = Date(), endTime: Date? = nil) {
        self.name = name; self.arguments = arguments; self.status = status; self.result = result; self.error = error; self.startTime = startTime; self.endTime = endTime
    }

    public enum ToolCallStatus: String, Sendable { case pending, executing, completed, failed }
}

@MainActor
public final class ToolCallManager: ObservableObject, Sendable {
    public static let shared = ToolCallManager()
    @Published public private(set) var activeToolCalls: [DetectedToolCall] = []
    @Published public private(set) var toolCallHistory: [DetectedToolCall] = []
    @Published public private(set) var pendingApprovals: [DetectedToolCall] = []
    @Published public private(set) var currentRound = 0

    private let maxToolRounds = 3
    private let mcpClient = MCPClient.shared

    private init() {}

    public func parseToolCalls(from text: String) -> [DetectedToolCall] { return [] }
    public func executeToolCalls(_ calls: [DetectedToolCall]) async -> [DetectedToolCall] { return [] }
    public func approveToolCall(id: UUID) async -> DetectedToolCall? { return nil }
    public func rejectToolCall(id: UUID) -> DetectedToolCall? { return nil }
    public func addActiveToolCalls(_ calls: [DetectedToolCall]) {}
    public func clearActiveToolCalls() { activeToolCalls.removeAll(); pendingApprovals.removeAll(); currentRound = 0 }
    public func reset() { activeToolCalls.removeAll(); toolCallHistory.removeAll(); pendingApprovals.removeAll(); currentRound = 0 }
    public var hasReachedMaxRounds: Bool { currentRound >= maxToolRounds }

    // MARK: - InferenceManager API (using InferenceEvents types)

    /// Parse tool calls from model output, returning InferenceEvents.ToolCall array and clean text.
    public func parseToolCallsForInference(from text: String) -> (calls: [ToolCall], cleanText: String) {
        return ([], text)
    }

    /// Execute tool calls and return InferenceEvents.ToolResult array.
    public func executeToolCallsForInference(_ calls: [ToolCall]) async -> [ToolResult] {
        return []
    }

    /// Generate system prompt for tool calling based on available MCP tools.
    public static func toolCallingSystemPrompt(availableTools: [MCPTool], nativeQwenFormat: Bool) -> String {
        guard !availableTools.isEmpty else { return "" }

        var prompt = "You have access to the following tools:\n\n"
        
        for tool in availableTools {
            prompt += "## \(tool.name)\n"
            prompt += "\(tool.description)\n\n"
            
            if !tool.parameters.isEmpty {
                prompt += "Parameters:\n"
                for (paramName, param) in tool.parameters {
                    let required = param.required ? " (required)" : " (optional)"
                    prompt += "- \(paramName): \(param.description)\(required)\n"
                }
                prompt += "\n"
            }
        }
        
        if nativeQwenFormat {
            prompt += "To use a tool, respond with a JSON object in the following format:\n"
            prompt += "<tool_call>{\"name\": \"tool_name\", \"arguments\": {\"arg1\": \"value1\", \"arg2\": \"value2\"}}</tool_call>\n\n"
            prompt += "You can invoke multiple tools in a single response by including multiple tool_call blocks.\n"
        } else {
            prompt += "To use a tool, respond with a JSON object in the following format:\n"
            prompt += "{\"tool\": \"tool_name\", \"arguments\": {\"arg1\": \"value1\", \"arg2\": \"value2\"}}\n\n"
            prompt += "Only invoke one tool at a time. Wait for the tool result before invoking another tool.\n"
        }
        
        return prompt
    }
}

public struct ToolCallCardView: View {
    public let call: DetectedToolCall
    public let onApprove: (() -> Void)?
    public let onReject: (() -> Void)?
    public init(call: DetectedToolCall, onApprove: (() -> Void)? = nil, onReject: (() -> Void)? = nil) { self.call = call; self.onApprove = onApprove; self.onReject = onReject }
    public var body: some View { Text("ToolCallCardView: \(call.name)") }
}
