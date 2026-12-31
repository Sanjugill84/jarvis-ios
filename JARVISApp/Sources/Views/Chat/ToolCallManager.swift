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
}

public struct ToolCallCardView: View {
    public let call: DetectedToolCall
    public let onApprove: (() -> Void)?
    public let onReject: (() -> Void)?
    public init(call: DetectedToolCall, onApprove: (() -> Void)? = nil, onReject: (() -> Void)? = nil) { self.call = call; self.onApprove = onApprove; self.onReject = onReject }
    public var body: some View { Text("ToolCallCardView: \(call.name)") }
}
