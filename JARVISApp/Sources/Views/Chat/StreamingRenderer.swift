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

public struct StreamingMarkdownRendererView: View {
    public let content: RenderedContent
    public let isStreaming: Bool
    public let tokensPerSecond: Double
    public init(content: RenderedContent, isStreaming: Bool, tokensPerSecond: Double) { self.content = content; self.isStreaming = isStreaming; self.tokensPerSecond = tokensPerSecond }
    public var body: some View { Text("StreamingMarkdownRendererView") }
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
