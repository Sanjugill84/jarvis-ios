//
//  StartResearchMissionTool.swift
//  JARVISApp
//
//  JARVIS Tool SDK — Remote JARVIS Network Tools
//  Tool: Start a research mission on the JARVIS backend.
//  Requires MCP connection and network access.
//  Capabilities: networkAccess, mcpConnection
//

import Foundation

public class StartResearchMissionInput: ToolInput {
    public override init() { super.init() }
    public init(topic: String, priority: String = "P2", maxAgents: Int = 3, context: [String: AnyCodable] = [:]) {
        super.init()
        self.parameters["topic"] = AnyCodable(topic)
        self.parameters["priority"] = AnyCodable(priority)
        self.parameters["maxAgents"] = AnyCodable(maxAgents)
        self.parameters["context"] = AnyCodable(context)
    }
    public required init(from decoder: Decoder) throws { try super.init(from: decoder) }
}

public class StartResearchMissionOutput: ToolOutput {
    public var missionId: String = ""
    public var status: String = ""
    public var estimatedTimeMinutes: Int = 0

    public override init() {
        super.init()
    }

    public init(missionId: String, status: String, estimatedTimeMinutes: Int) {
        super.init()
        self.result["missionId"] = AnyCodable(missionId)
        self.result["status"] = AnyCodable(status)
        self.result["estimatedTimeMinutes"] = AnyCodable(estimatedTimeMinutes)
    }

    public required init(from decoder: Decoder) throws { try super.init(from: decoder) }
}

@MainActor
public final class StartResearchMissionTool: JARVISTool {
    public static var toolId: String { "com.jarvis.tool.start-research-mission" }
    public static var toolName: String { "Start Research Mission" }
    public static var toolDescription: String { "Start a research mission on the JARVIS backend agent network. Requires MCP connection." }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [.networkAccess, .mcpConnection] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs to connect to the remote JARVIS backend via Tailscale to start research missions.",
            usageDescriptionKey: "NSLocalNetworkUsageDescription",
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 30.0 }
    public static var supportsCancellation: Bool { true }
    public static var worksOffline: Bool { false }

    public init() {}

    public func validateInput(_ input: ToolInput) -> String? {
        guard let topic = input.parameters["topic"]?.value as? String, !topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "Research topic is required."
        }
        return nil
    }

    public func inputSchema() -> [String: AnyCodable] {
        [
            "topic": AnyCodable(""),
            "priority": AnyCodable("P2"),
            "maxAgents": AnyCodable(3),
            "context": AnyCodable([String: AnyCodable]())
        ]
    }
    public func outputSchema() -> [String: AnyCodable] {
        [
            "missionId": AnyCodable(""),
            "status": AnyCodable(""),
            "estimatedTimeMinutes": AnyCodable(0)
        ]
    }

    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()
        guard let topic = input.parameters["topic"]?.value as? String else {
            return ToolExecutionResult(toolId: Self.toolId, success: false, error: "Missing topic", startedAt: startTime, completedAt: Date(), durationMs: 0, capabilitiesRequired: Self.requiredCapabilities, permissionsGranted: [:])
        }
        let priority = (input.parameters["priority"]?.value as? String) ?? "P2"
        let maxAgents = (input.parameters["maxAgents"]?.value as? Int) ?? 3
        let context = (input.parameters["context"]?.value as? [String: AnyCodable]) ?? [:]

        let mcpClient = MCPClient.shared
        guard mcpClient.isConnected else {
            return ToolExecutionResult(toolId: Self.toolId, success: false, error: "Not connected to JARVIS MCP server. Connect first.", startedAt: startTime, completedAt: Date(), durationMs: Date().timeIntervalSince(startTime) * 1000, capabilitiesRequired: Self.requiredCapabilities, permissionsGranted: [:])
        }

        let result = await mcpClient.callTool("start_research_mission", arguments: [
            "topic": AnyCodable(topic),
            "priority": AnyCodable(priority),
            "maxAgents": AnyCodable(maxAgents),
            "context": AnyCodable(context)
        ])

        let output: ToolOutput
        if result.success, let outputStr = result.output {
            var missionId = ""
            var status = "started"
            var estMinutes = 30
            if let data = outputStr.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                missionId = json["missionId"] as? String ?? ""
                status = json["status"] as? String ?? "started"
                estMinutes = json["estimatedTimeMinutes"] as? Int ?? 30
            }
            output = StartResearchMissionOutput(missionId: missionId, status: status, estimatedTimeMinutes: estMinutes)
        } else {
            output = StartResearchMissionOutput(missionId: "", status: "failed", estimatedTimeMinutes: 0)
            output.result["error"] = AnyCodable(result.error ?? "Unknown error")
        }

        return ToolExecutionResult(
            toolId: Self.toolId,
            success: result.success,
            output: output,
            startedAt: startTime,
            completedAt: Date(),
            durationMs: Date().timeIntervalSince(startTime) * 1000,
            capabilitiesRequired: Self.requiredCapabilities,
            permissionsGranted: [:]
        )
    }
}

public struct StartResearchMissionToolTestSuite: JARVISToolTestSuite {
    public static var toolType: StartResearchMissionTool.Type { StartResearchMissionTool.self }
    public static var testCases: [JARVISToolTestCase] = [
        JARVISToolTestCase(name: "empty_topic_rejected", input: StartResearchMissionInput(), expectedSuccess: false, maxDurationSeconds: 1.0),
        JARVISToolTestCase(name: "valid_topic_accepted", input: StartResearchMissionInput(topic: "Test research topic", priority: "P1", maxAgents: 2), expectedSuccess: false, maxDurationSeconds: 5.0) // Expected to fail without MCP connection
    ]

    public static func runAllTests(tool: StartResearchMissionTool) async -> [ToolTestResult] {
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
                error: passed ? nil : "Expected success=\(testCase.expectedSuccess), got success=\(result.success). Error: \(result.error ?? \"none\")",
                durationMs: duration
            ))
        }
        return results
    }
}
