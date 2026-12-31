//
//  StreamingRenderer.swift
//  JARVISApp
//

import SwiftUI
import Combine

@MainActor
public final class StreamingMarkdownParser: ObservableObject, Sendable {
    @Published public private(set) var fullText = ""
    @Published public private(set) var thinkingBlocks: [ThinkingBlock] = []
    @Published public private(set) var codeBlocks: [CodeBlock] = []
    @Published public private(set) var latexBlocks: [LatexBlock] = []
    @Published public private(set) var tables: [Table] = []
    @Published public private(set) var toolCalls: [DetectedToolCall] = []

    public init() {}

    public func process(_ token: String) { fullText += token }
    public func finalize() {}
}

public struct ThinkingBlock: Identifiable, Sendable {
    public let id = UUID()
    public let text: String
    public let startTime: Date
    public let endTime: Date?
    public var isExpanded: Bool = false
}

public struct CodeBlock: Identifiable, Sendable {
    public let id = UUID()
    public let code: String
    public let language: String
}

public struct LatexBlock: Identifiable, Sendable {
    public let id = UUID()
    public let latex: String
}

public struct Table: Identifiable, Sendable {
    public let id = UUID()
    public let rows: [[String]]
}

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

public struct StreamingMarkdownView: View {
    public let content: RenderedContent
    public let isStreaming: Bool
    public let tokensPerSecond: Double
    public init(content: RenderedContent, isStreaming: Bool, tokensPerSecond: Double) { self.content = content; self.isStreaming = isStreaming; self.tokensPerSecond = tokensPerSecond }
    public var body: some View { Text("StreamingMarkdownView") }
}

public struct RenderedContent: Sendable {
    public let text: String
    public let codeBlocks: [CodeBlock]
    public let latexBlocks: [LatexBlock]
    public let tables: [Table]
    public let thinkingBlocks: [ThinkingBlock]
    public let toolCalls: [DetectedToolCall]
    public init(text: String = "", codeBlocks: [CodeBlock] = [], latexBlocks: [LatexBlock] = [], tables: [Table] = [], thinkingBlocks: [ThinkingBlock] = [], toolCalls: [DetectedToolCall] = []) { self.text = text; self.codeBlocks = codeBlocks; self.latexBlocks = latexBlocks; self.tables = tables; self.thinkingBlocks = thinkingBlocks; self.toolCalls = toolCalls }
}
