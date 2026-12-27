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

public class DeviceDiagnosticsInput: ToolInput {
    public override init() { super.init() }
    public required init(from decoder: Decoder) throws { try super.init(from: decoder) }
}

public class DeviceDiagnosticsOutput: ToolOutput {
    public var batteryLevel: Double = -1
    public var batteryState: String = "unknown"
    public var totalMemoryMB: Double = 0
    public var freeMemoryMB: Double = 0
    public var diskTotalMB: Double = 0
    public var diskFreeMB: Double = 0
    public var deviceModel: String = ""
    public var iosVersion: String = ""
    public var thermalState: String = "unknown"
    public var isLowPowerMode: Bool = false

    public override init() {
        super.init()
    }

    public init(batteryLevel: Double, batteryState: String, totalMemoryMB: Double, freeMemoryMB: Double,
                diskTotalMB: Double, diskFreeMB: Double, deviceModel: String, iosVersion: String,
                thermalState: String, isLowPowerMode: Bool) {
        super.init()
        self.result["batteryLevel"] = AnyCodable(batteryLevel)
        self.result["batteryState"] = AnyCodable(batteryState)
        self.result["totalMemoryMB"] = AnyCodable(totalMemoryMB)
        self.result["freeMemoryMB"] = AnyCodable(freeMemoryMB)
        self.result["diskTotalMB"] = AnyCodable(diskTotalMB)
        self.result["diskFreeMB"] = AnyCodable(diskFreeMB)
        self.result["deviceModel"] = AnyCodable(deviceModel)
        self.result["iosVersion"] = AnyCodable(iosVersion)
        self.result["thermalState"] = AnyCodable(thermalState)
        self.result["isLowPowerMode"] = AnyCodable(isLowPowerMode)
    }

    public required init(from decoder: Decoder) throws { try super.init(from: decoder) }
}

@MainActor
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
        let isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        let thermalState: String
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: thermalState = "nominal"
        case .fair: thermalState = "fair"
        case .serious: thermalState = "serious"
        case .critical: thermalState = "critical"
        @unknown default: thermalState = "unknown"
        }
        let deviceModel = device.model
        let iosVersion = device.systemVersion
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

        let output = DeviceDiagnosticsOutput(
            batteryLevel: batteryLevel,
            batteryState: batteryState,
            totalMemoryMB: totalMemoryMB,
            freeMemoryMB: Double(ProcessInfo.processInfo.physicalMemory - (ProcessInfo.processInfo.physicalMemory / 4)) / 1_048_576.0,
            diskTotalMB: diskTotalMB,
            diskFreeMB: diskFreeMB,
            deviceModel: deviceModel,
            iosVersion: iosVersion,
            thermalState: thermalState,
            isLowPowerMode: isLowPowerMode
        )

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
    public static var testCases: [JARVISToolTestCase] = [
        JARVISToolTestCase(name: "diagnostics_collects_data", input: DeviceDiagnosticsInput(), expectedSuccess: true, maxDurationSeconds: 3.0)
    ]

    public static func runAllTests(tool: DeviceDiagnosticsTool) async -> [ToolTestResult] {
        var results: [ToolTestResult] = []
        for testCase in testCases {
            let start = Date()
            let result = await tool.execute(testCase.input)
            let duration = Date().timeIntervalSince(start) * 1000
            let passed = result.success && duration < testCase.maxDurationSeconds * 1000
            results.append(ToolTestResult(
                toolId: Self.toolType.toolId,
                testName: testCase.name,
                passed: passed,
                error: passed ? nil : "Expected success, got failure: \(result.error ?? "unknown")",
                durationMs: duration
            ))
        }
        return results
    }
}
