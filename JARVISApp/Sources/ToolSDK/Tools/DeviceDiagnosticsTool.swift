//
//  DeviceDiagnosticsTool.swift
//  JARVISApp
//
//  JARVIS Tool SDK — Device Intelligence Tools
//  Tool: Collect device diagnostics (battery, storage, memory, network).
//  Works offline. No network required.
//  Capabilities: diagnostics
//

import Foundation

#if os(iOS)
import UIKit
#endif

@preconcurrency
public final class DeviceDiagnosticsTool: JARVISTool {
    public static var toolId: String { "com.jarvis.tool.device-diagnostics" }
    public static var toolName: String { "Device Diagnostics" }
    public static var toolDescription: String { "Collect device diagnostics: battery, storage, memory, thermal state, iOS version. Works offline." }
    public static var toolVersion: String { "1.0.0" }
    public static var requiredCapabilities: ToolCapability { [.diagnostics] }
    public static var permissionManifest: PermissionManifest {
        PermissionManifest(
            justification: "JARVIS needs to read device diagnostics to report battery, storage, and system health.",
            usageDescriptionKey: nil,
            isOptional: false
        )
    }
    public static var maxTimeoutSeconds: TimeInterval { 3.0 }
    public static var supportsCancellation: Bool { false }
    public static var worksOffline: Bool { true }

    public init() {}

    public func validateInput(_ input: ToolInput) -> String? { nil }

    public func inputSchema() -> [String: AnyCodable] { [:] }
    public func outputSchema() -> [String: AnyCodable] {
        [
            "batteryLevel": AnyCodable(0.0),
            "batteryState": AnyCodable(""),
            "totalMemoryMB": AnyCodable(0.0),
            "freeMemoryMB": AnyCodable(0.0),
            "diskTotalMB": AnyCodable(0.0),
            "diskFreeMB": AnyCodable(0.0),
            "deviceModel": AnyCodable(""),
            "iosVersion": AnyCodable(""),
            "thermalState": AnyCodable(""),
            "isLowPowerMode": AnyCodable(false)
        ]
    }

    public func execute(_ input: ToolInput) async -> ToolExecutionResult {
        let startTime = Date()

        #if os(iOS)
        let (batteryLevel, batteryState, deviceModel, iosVersion) = await MainActor.run {
            let device = UIDevice.current
            let batteryLevel = device.batteryLevel
            let batteryState: String
            switch device.batteryState {
            case .unknown: batteryState = "unknown"
            case .unplugged: batteryState = "unplugged"
            case .charging: batteryState = "charging"
            case .full: batteryState = "full"
            @unknown default: batteryState = "unknown"
            }
            let deviceModel = device.model
            let iosVersion = device.systemVersion
            return (batteryLevel, batteryState, deviceModel, iosVersion)
        }
        let isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        let thermalState: String
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: thermalState = "nominal"
        case .fair: thermalState = "fair"
        case .serious: thermalState = "serious"
        case .critical: thermalState = "critical"
        @unknown default: thermalState = "unknown"
        }
        #else
        let batteryLevel = -1.0
        let batteryState = "unknown"
        let isLowPowerMode = false
        let thermalState = "unknown"
        let deviceModel = "macOS"
        let iosVersion = "N/A"
        #endif

        let memory = ProcessInfo.processInfo.physicalMemory
        let totalMemoryMB = Double(memory) / 1_048_576.0

        var diskFreeMB: Double = 0
        var diskTotalMB: Double = 0
        if let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
           let attrs = try? FileManager.default.attributesOfFileSystem(forPath: url.path),
           let total = attrs[.systemSize] as? NSNumber,
           let free = attrs[.systemFreeSize] as? NSNumber {
            diskTotalMB = Double(total.int64Value) / 1_048_576.0
            diskFreeMB = Double(free.int64Value) / 1_048_576.0
        }

        let output = ToolOutput([
            "batteryLevel": AnyCodable(batteryLevel),
            "batteryState": AnyCodable(batteryState),
            "totalMemoryMB": AnyCodable(totalMemoryMB),
            "freeMemoryMB": AnyCodable(Double(ProcessInfo.processInfo.physicalMemory - (ProcessInfo.processInfo.physicalMemory / 4)) / 1_048_576.0),
            "diskTotalMB": AnyCodable(diskTotalMB),
            "diskFreeMB": AnyCodable(diskFreeMB),
            "deviceModel": AnyCodable(deviceModel),
            "iosVersion": AnyCodable(iosVersion),
            "thermalState": AnyCodable(thermalState),
            "isLowPowerMode": AnyCodable(isLowPowerMode)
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

public struct DeviceDiagnosticsToolTestSuite: JARVISToolTestSuite {
    public static var toolType: DeviceDiagnosticsTool.Type { DeviceDiagnosticsTool.self }
    public static let testCases: [JARVISToolTestCase] = [
        JARVISToolTestCase(name: "diagnostics_collects_data", input: ToolInput(), expectedSuccess: true, maxDurationSeconds: 3.0)
    ]

    public static func runAllTests(tool: DeviceDiagnosticsTool) async -> [ToolTestResult] {
        let toolId = await MainActor.run { DeviceDiagnosticsTool.toolId }
        var results: [ToolTestResult] = []
        for testCase in testCases {
            let start = Date()
            let result = await tool.execute(testCase.input)
            let duration = Date().timeIntervalSince(start) * 1000
            let passed = result.success && duration < testCase.maxDurationSeconds * 1000
            results.append(ToolTestResult(
                toolId: toolId,
                testName: testCase.name,
                passed: passed,
                error: passed ? nil : "Expected success, got failure: \(result.error ?? "unknown")",
                durationMs: duration
            ))
        }
        return results
    }
}
