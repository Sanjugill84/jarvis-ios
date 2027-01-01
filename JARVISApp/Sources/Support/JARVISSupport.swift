import Foundation
#if canImport(UIKit)
import UIKit
#endif

// MARK: - ProcessInfo Helpers

extension ProcessInfo {
    /// Estimated memory currently available to the app in bytes.
    /// Uses the jetsam-aware `os_proc_available_memory()` when available,
    /// falling back to half of the physical memory.
    var physicalMemoryAvailable: UInt64 {
        #if os(iOS) || os(visionOS)
        let available = os_proc_available_memory()
        if available > 0 {
            return UInt64(available)
        }
        #endif
        return physicalMemory / 2
    }

    /// Whether the process is running in the iOS Simulator.
    var isSimulator: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }
}

// MARK: - Diagnostics Report

/// Snapshot of device and runtime health produced by `InferenceManager.runDiagnostics()`.
public struct DiagnosticsReport: Sendable, Codable, Equatable {
    public let deviceModel: String
    public let iosVersion: String
    public let memoryUsageMB: Double
    public let diskFreeMB: Double
    public let localModelLoaded: Bool
    public let mcpConnected: Bool
    public let tailscaleConnected: Bool
    public let inferenceLatencyMs: Double
    public let timestamp: Date

    public init(
        deviceModel: String,
        iosVersion: String,
        memoryUsageMB: Double,
        diskFreeMB: Double,
        localModelLoaded: Bool,
        mcpConnected: Bool,
        tailscaleConnected: Bool,
        inferenceLatencyMs: Double,
        timestamp: Date = Date()
    ) {
        self.deviceModel = deviceModel
        self.iosVersion = iosVersion
        self.memoryUsageMB = memoryUsageMB
        self.diskFreeMB = diskFreeMB
        self.localModelLoaded = localModelLoaded
        self.mcpConnected = mcpConnected
        self.tailscaleConnected = tailscaleConnected
        self.inferenceLatencyMs = inferenceLatencyMs
        self.timestamp = timestamp
    }
}

// MARK: - String Helpers

extension String {
    /// Returns the string trimmed of leading/trailing characters in the given set.
    func truncatingCharacters(in set: CharacterSet) -> String {
        trimmingCharacters(in: set).trimmingCharacters(in: .newlines)
    }
}
