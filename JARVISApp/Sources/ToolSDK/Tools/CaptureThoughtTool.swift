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

/// Input for CaptureThoughtTool.
public class CaptureThoughtInput: ToolInput {
    public var thought: String = ""
    public var importance: Double = 1.0
    public var tags: [String] = []
    public var source: String = "voice" // voice, text, widget, shortcut

    public init() {
        super.init()
    }

    public init(thought: String, importance: Double = 1.0, tags: [String] = [], source: String = "voice") {
        super.init()
        self.parameters["thought"] = AnyCodable(thought)
        self.parameters["importance"] = AnyCodable(importance)
        self.parameters["tags"] = AnyCodable(tags)
        self.parameters["source"] = AnyCodable(source)
    }

    public required init(from decoder: Decoder) throws {
        try super.init(from: decoder)
    }
}

/// Output for CaptureThoughtTool.
public class CaptureThoughtOutput: ToolOutput {
    public var thoughtId: String = ""

    public override init() {
        super.init()
    }

    public init(thoughtId: String) {
        super.init()
        self.result["thoughtId"] = AnyCodable(thoughtId)
        self.result["stored"] = AnyCodable(true)
    }

    public required init(from decoder: Decoder) throws {
        try super.init(from: decoder)
    }
}

/// CaptureThoughtTool — saves a thought to JARVIS persistent memory.
@MainActor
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

    private let memoryManager = MemoryManager.shared

    public init() {}

    public func validateInput(_ input: ToolInput) -> String? {
        guard let thought = input.parameters["thought"]?.value as? String, !thought.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "Thought text is required and must not be empty."
        }
        return nil
    }

    public func inputSchema() -> [String: AnyCodable] {
        [
            "thought": AnyCodable(""),
            "importance": AnyCodable(1.0),
            "tags": AnyCodable([]),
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
        let message = Message(
            text: "[Thought] \(thought)",
            isUser: true,
            modelUsed: "jars-local",
            latencyMs: nil
        )

        // Persist via MemoryManager
        if let conv = memoryManager.allConversations.first {
            memoryManager.addMessage(message, to: conv)
        } else {
            let conv = memoryManager.createConversation(title: "Thoughts \(Date().formatted(.dateTime.month().day().year()))")
            memoryManager.addMessage(message, to: conv)
        }

        let output = CaptureThoughtOutput(thoughtId: thoughtId)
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
    public static var testCases: [JARVISToolTestCase] = [
        JARVISToolTestCase(
            name: "valid_thought_capture",
            input: CaptureThoughtInput(thought: "Test thought from JARVIS tool suite", importance: 0.8, tags: ["test"], source: "test"),
            expectedSuccess: true,
            maxDurationSeconds: 2.0
        ),
        JARVISToolTestCase(
            name: "empty_thought_rejected",
            input: CaptureThoughtInput(thought: "", importance: 1.0, tags: [], source: "test"),
            expectedSuccess: false,
            maxDurationSeconds: 1.0
        ),
        JARVISToolTestCase(
            name: "whitespace_only_thought_rejected",
            input: CaptureThoughtInput(thought: "   \n\t  ", importance: 1.0, tags: [], source: "test"),
            expectedSuccess: false,
            maxDurationSeconds: 1.0
        )
    ]

    public static func runAllTests(tool: CaptureThoughtTool) async -> [ToolTestResult] {
        var results: [ToolTestResult] = []
        for testCase in testCases {
            let start = Date()
            let result = await tool.execute(testCase.input)
            let duration = Date().timeIntervalSince(start) * 1000
            let passed = (result.success == testCase.expectedSuccess) && (duration < testCase.maxDurationSeconds * 1000)
            results.append(ToolTestResult(
                toolId: Self.toolType.toolId,
                testName: testCase.name,
                passed: passed,
                error: passed ? nil : "Expected success=\(testCase.expectedSuccess), got success=\(result.success). Duration=\(duration)ms",
                durationMs: duration
            ))
        }
        return results
    }
}
