//
//  ReasoningManager.swift
//  JARVISApp
//
//  Thinking blocks management with foldable UI, "Thought for Xs" summary,
//  expand/collapse animation, and copy reasoning text.
//


import SwiftUI
import Combine

// MARK: - ThinkingBlock

/// Represents a single thinking/reasoning block from the model.
public struct ThinkingBlock: Identifiable, Sendable {
    public let id = UUID()
    public let text: String
    public let startTime: Date
    public let endTime: Date?
    public var isExpanded: Bool = false

    public var duration: TimeInterval {
        (endTime ?? Date()).timeIntervalSince(startTime)
    }

    public var formattedDuration: String {
        let seconds = Int(duration)
        if seconds < 60 {
            return "\(seconds)s"
        } else {
            let minutes = seconds / 60
            let remainingSeconds = seconds % 60
            return "\(minutes)m \(remainingSeconds)s"
        }
    }

    public var summary: String {
        "Thought for \(formattedDuration)"
    }

    public var preview: String {
        let lines = text.split(separator: "\n")
        let firstLine = lines.first ?? ""
        return String(firstLine.prefix(100))
    }
}

// MARK: - ReasoningManager

/// Manages thinking blocks detection, display state, and user interactions.
@MainActor
public final class ReasoningManager: ObservableObject, Sendable {
    @Published public private(set) var thinkingBlocks: [ThinkingBlock] = []
    @Published public private(set) var currentReasoningText: String = ""
    @Published public private(set) var isReasoning: Bool = false

    private var currentBlockStartTime: Date?
    private var reasoningStartPatterns = [
        "🤔", "<reasoning>", "Thinking", "Thought Process",
        "Let me think", "Let me reason", "Step by step"
    ]
    private var reasoningEndPatterns = [
        "💭", "</reasoning>", "Done thinking", "Conclusion",
        "Final answer", "In summary"
    ]

    public init() {}

    /// Process incoming streaming text to detect thinking blocks.
    public func processToken(_ token: String) {
        currentReasoningText += token
        detectReasoningBoundaries()
    }

    /// Finalize the current reasoning block.
    public func finalize() {
        if isReasoning && !currentReasoningText.isEmpty {
            let block = ThinkingBlock(
                text: currentReasoningText.trimmingCharacters(in: .whitespacesAndNewlines),
                startTime: currentBlockStartTime ?? Date(),
                endTime: Date()
            )
            thinkingBlocks.append(block)
            currentReasoningText = ""
            isReasoning = false
            currentBlockStartTime = nil
        }
    }

    /// Toggle expansion state of a thinking block.
    public func toggleExpansion(for blockId: UUID) {
        if let index = thinkingBlocks.firstIndex(where: { $0.id == blockId }) {
            thinkingBlocks[index].isExpanded.toggle()
        }
    }

    /// Expand all thinking blocks.
    public func expandAll() {
        for index in thinkingBlocks.indices {
            thinkingBlocks[index].isExpanded = true
        }
    }

    /// Collapse all thinking blocks.
    public func collapseAll() {
        for index in thinkingBlocks.indices {
            thinkingBlocks[index].isExpanded = false
        }
    }

    /// Get copyable text for a thinking block.
    public func copyText(for blockId: UUID) -> String? {
        thinkingBlocks.first { $0.id == blockId }?.text
    }

    /// Clear all thinking blocks (call between conversations).
    public func clear() {
        thinkingBlocks.removeAll()
        currentReasoningText = ""
        isReasoning = false
        currentBlockStartTime = nil
    }

    private func detectReasoningBoundaries() {
        let fullText = currentReasoningText

        // Check for start patterns
        for pattern in reasoningStartPatterns {
            if fullText.contains(pattern) && !isReasoning {
                isReasoning = true
                currentBlockStartTime = Date()
                // Remove the marker from display text
                currentReasoningText = fullText.replacingOccurrences(of: pattern, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }

        // Check for end patterns
        if isReasoning {
            for pattern in reasoningEndPatterns {
                if fullText.contains(pattern) {
                    isReasoning = false
                    currentReasoningText = fullText.replacingOccurrences(of: pattern, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                    finalize()
                    break
                }
            }
        }
    }
}

// MARK: - ThinkingBlockView

/// Visual representation of a thinking block with foldable UI.
public struct ThinkingBlockView: View {
    public let block: ThinkingBlock
    public let onToggle: () -> Void
    public let onCopy: () -> Void

    @Environment(\.accessibilityReduceMotion) var reduceMotion

    public init(block: ThinkingBlock, onToggle: @escaping () -> Void, onCopy: @escaping () -> Void) {
        self.block = block
        self.onToggle = onToggle
        self.onCopy = onCopy
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header with summary
            Button(action: onToggle) {
                HStack {
                    Image(systemName: "brain")
                        .font(.caption)
                        .foregroundColor(.orange)
                    Text(block.summary)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.orange)
                    Spacer()
                    Image(systemName: block.isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 4)
            }
            .buttonStyle(PlainButtonStyle())

            // Content (expanded or streaming)
            if block.isExpanded {
                Text(block.text.isEmpty ? "..." : block.text)
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
                    .padding(12)
                    .background(Color.orange.opacity(0.1))
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.orange.opacity(0.3), lineWidth: 1)
                    )
                    .contextMenu {
                        Button(action: onCopy) {
                            Label("Copy Reasoning", systemImage: "doc.on.doc")
                        }
                    }
            }
        }
        .padding(14)
        .background(Color(.systemGray6))
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
        )
    }
}

// MARK: - ReasoningBlocksSection

/// Section displaying all thinking blocks.
public struct ReasoningBlocksSection: View {
    public let blocks: [ThinkingBlock]
    public let onToggle: (UUID) -> Void
    public let onCopy: (UUID) -> Void

    public init(
        blocks: [ThinkingBlock],
        onToggle: @escaping (UUID) -> Void,
        onCopy: @escaping (UUID) -> Void
    ) {
        self.blocks = blocks
        self.onToggle = onToggle
        self.onCopy = onCopy
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(blocks) { block in
                ThinkingBlockView(
                    block: block,
                    onToggle: { onToggle(block.id) },
                    onCopy: { onCopy(block.id) }
                )
            }
        }
    }
}
