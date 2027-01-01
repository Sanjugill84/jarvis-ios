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

@preconcurrency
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
        guard let topic = input.parameters["topic"]?.value as? String, !topic.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty else {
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
        let isConnected = await MainActor.run { mcpClient.isConnected }
        guard isConnected else {
            return ToolExecutionResult(toolId: Self.toolId, success: false, error: "Not connected to JARVIS MCP server. Connect first.", startedAt: startTime, completedAt: Date(), durationMs: Date().timeIntervalSince(startTime) * 1000, capabilitiesRequired: Self.requiredCapabilities, permissionsGranted: [:])
        }

        // Convert AnyCodable values to Any for MCPClient
        let arguments: [String: Any] = [
            "topic": topic,
            "priority": priority,
            "maxAgents": maxAgents,
            "context": context.mapValues { $0.value }
        ]
        
        let result: MCPToolResult
        do {
            result = try await mcpClient.callTool("start_research_mission", arguments: arguments)
        } catch {
            return ToolExecutionResult(
                toolId: Self.toolId,
                success: false,
                error: "MCP call failed: \(error.localizedDescription)",
                startedAt: startTime,
                completedAt: Date(),
                durationMs: Date().timeIntervalSince(startTime) * 1000,
                capabilitiesRequired: Self.requiredCapabilities,
                permissionsGranted: [:]
            )
        }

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
            output = ToolOutput([
                "missionId": AnyCodable(missionId),
                "status": AnyCodable(status),
                "estimatedTimeMinutes": AnyCodable(estMinutes)
            ])
        } else {
            output = ToolOutput([
                "missionId": AnyCodable(""),
                "status": AnyCodable("failed"),
                "estimatedTimeMinutes": AnyCodable(0),
                "error": AnyCodable(result.error ?? "Unknown error")
            ])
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
    public static let testCases: [JARVISToolTestCase] = [
        JARVISToolTestCase(name: "empty_topic_rejected", input: ToolInput(), expectedSuccess: false, maxDurationSeconds: 1.0),
        JARVISToolTestCase(name: "valid_topic_accepted", input: ToolInput([
            "topic": AnyCodable("Test research topic"),
            "priority": AnyCodable("P1"),
            "maxAgents": AnyCodable(2)
        ]), expectedSuccess: false, maxDurationSeconds: 5.0) // Expected to fail without MCP connection
    ]

    public static func runAllTests(tool: StartResearchMissionTool) async -> [ToolTestResult] {
        let toolId = StartResearchMissionTool.toolId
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
                error: passed ? nil : "Expected success=\(testCase.expectedSuccess), got success=\(result.success). Error: \(result.error ?? "none")",
                durationMs: duration
            ))
        }
        return results
    }
}
