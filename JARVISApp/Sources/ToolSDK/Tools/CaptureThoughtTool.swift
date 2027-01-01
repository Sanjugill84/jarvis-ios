//
//  CaptureThoughtTool.swift
//  JARVISApp
//
//  JARVIS Tool SDK — Personal Intelligence Tools
//  Tool: Capture a thought/idea into JARVIS persistent memory.
//  Works offline. No network required.
//  Capabilities: none (local file write).
//

import Foundation

/// CaptureThoughtTool — saves a thought to JARVIS persistent memory.
@preconcurrency
public final class CaptureThoughtTool: JARVISTool {
    public static var toolId: String { "com.jarvis.tool.capture-thought" }
    public static var toolName: String { "Capture Thought" }
    public static var toolDescription: String { "Save a thought, idea, or insight to JARVIS persistent memory. Works offline." }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs to save your thoughts to persistent memory so they can be retrieved later.",
            usageDescriptionKey: nil,
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 5.0 }
    public static var supportsCancellation: Bool { false }
    public static var worksOffline: Bool { true }

    public init() {}

    public func validateInput(_ input: ToolInput) -> String? {
        guard let thought = input.parameters["thought"]?.value as? String,
              !thought.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty else {
            return "Thought text is required and must not be empty."
        }
        return nil
    }

    public func inputSchema() -> [String: AnyCodable] {
        [
            "thought": AnyCodable(""),
            "importance": AnyCodable(1.0),
            "tags": AnyCodable([String]()),
            "source": AnyCodable("voice")
        ]
    }

    public func outputSchema() -> [String: AnyCodable] {
        [
            "thoughtId": AnyCodable(""),
            "stored": AnyCodable(true)
        ]
    }

    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        guard let thought = input.parameters["thought"]?.value as? String else {
            return ToolExecutionResult(
                toolId: Self.toolId,
                success: false,
                error: "Missing thought parameter",
                startedAt: startTime,
                completedAt: Date(),
                durationMs: Date().timeIntervalSince(startTime) * 1000,
                capabilitiesRequired: Self.requiredCapabilities,
                permissionsGranted: [:]
            )
        }
        let importance = input.parameters["importance"]?.value as? Double ?? 1.0
        let tags = (input.parameters["tags"]?.value as? [String]) ?? []
        let source = (input.parameters["source"]?.value as? String) ?? "voice"

        let thoughtId = UUID().uuidString
        let _ = importance
        let _ = tags
        let _ = source
        let message = Message(
            text: "[Thought] \(thought)",
            isUser: true,
            modelUsed: "jars-local",
            latencyMs: nil
        )

        // Persist via MemoryManager (runs on MainActor)
        await MainActor.run {
            let manager = MemoryManager.shared
            let conversation: ChatConversation
            if let existing = manager.conversations.first {
                conversation = existing
            } else {
                conversation = ChatConversation(
                    title: "Thoughts \(Date().formatted(.dateTime.month().day().year()))"
                )
                manager.saveConversations(manager.conversations + [conversation])
            }
            manager.addMessage(message, to: conversation)
        }

        let output = ToolOutput([
            "thoughtId": AnyCodable(thoughtId),
            "stored": AnyCodable(true)
        ])
        return ToolExecutionResult(
            toolId: Self.toolId,
            success: true,
            output: output,
            startedAt: startTime,
            completedAt: Date(),
            durationMs: Date().timeIntervalSince(startTime) * 1000,
            capabilitiesRequired: Self.requiredCapabilities,
            permissionsGranted: [:]
        )
    }
}

// MARK: - CaptureThoughtTool Test Suite

public struct CaptureThoughtToolTestSuite: JARVISToolTestSuite {
    public static var toolType: CaptureThoughtTool.Type { CaptureThoughtTool.self }
    public static let testCases: [JARVISToolTestCase] = [
        JARVISToolTestCase(
            name: "valid_thought_capture",
            input: ToolInput([
                "thought": AnyCodable("Test thought from JARVIS tool suite"),
                "importance": AnyCodable(0.8),
                "tags": AnyCodable(["test"]),
                "source": AnyCodable("test")
            ]),
            expectedSuccess: true,
            maxDurationSeconds: 2.0
        ),
        JARVISToolTestCase(
            name: "empty_thought_rejected",
            input: ToolInput([
                "thought": AnyCodable(""),
                "importance": AnyCodable(1.0),
                "tags": AnyCodable([String]()),
                "source": AnyCodable("test")
            ]),
            expectedSuccess: false,
            maxDurationSeconds: 1.0
        ),
        JARVISToolTestCase(
            name: "whitespace_only_thought_rejected",
            input: ToolInput([
                "thought": AnyCodable("   \n\t  "),
                "importance": AnyCodable(1.0),
                "tags": AnyCodable([String]()),
                "source": AnyCodable("test")
            ]),
            expectedSuccess: false,
            maxDurationSeconds: 1.0
        )
    ]

    public static func runAllTests(tool: CaptureThoughtTool) async -> [ToolTestResult] {
        let toolId = await MainActor.run { CaptureThoughtTool.toolId }
        var results: [ToolTestResult] = []
        for testCase in testCases {
            let start = Date()
            let result = await tool.execute(testCase.input)
            let duration = Date().timeIntervalSince(start) * 1000
            let passed = (result.success == testCase.expectedSuccess) && (duration < testCase.maxDurationSeconds * 1000)
            results.append(ToolTestResult(
                toolId: toolId,
                testName: testCase.name,
                passed: passed,
                error: passed ? nil : "Expected success=\(testCase.expectedSuccess), got success=\(result.success). Duration=\(duration)ms",
                durationMs: duration
            ))
        }
        return results
    }
}
            expectedSuccess: true,
            maxDurationSeconds: 2.0
        ),
        JARVISToolTestCase(
            name: "empty_thought_rejected",
            input: ToolInput([
                "thought": AnyCodable(""),
                "importance": AnyCodable(1.0),
                "tags": AnyCodable([]),
                "source": AnyCodable("test")
            ]),
            expectedSuccess: false,
            maxDurationSeconds: 1.0
        ),
        JARVISToolTestCase(
            name: "whitespace_only_thought_rejected",
            input: ToolInput([
                "thought": AnyCodable("   \n\t  "),
                "importance": AnyCodable(1.0),
                "tags": AnyCodable([]),
                "source": AnyCodable("test")
            ]),
            expectedSuccess: false,
            maxDurationSeconds: 1.0
        )
    ]

    public static func runAllTests(tool: CaptureThoughtTool) async -> [ToolTestResult] {
        let toolId = await MainActor.run { CaptureThoughtTool.toolId }
        var results: [ToolTestResult] = []
        for testCase in testCases {
            let start = Date()
            let result = await tool.execute(testCase.input)
            let duration = Date().timeIntervalSince(start) * 1000
            let passed = (result.success == testCase.expectedSuccess) && (duration < testCase.maxDurationSeconds * 1000)
            results.append(ToolTestResult(
                toolId: toolId,
                testName: testCase.name,
                passed: passed,
                error: passed ? nil : "Expected success=\(testCase.expectedSuccess), got success=\(result.success). Duration=\(duration)ms",
                durationMs: duration
            ))
        }
        return results
    }
}
