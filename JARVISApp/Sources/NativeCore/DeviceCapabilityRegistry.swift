import Foundation
import UIKit
import DeviceKit

/// Device capability registry for JARVIS
@MainActor
final class DeviceCapabilityRegistry: ObservableObject {
    static let shared = DeviceCapabilityRegistry()

    @Published var deviceInfo: DeviceInfo
    @Published var capabilities: DeviceCapabilities
    @Published var thermalState: ProcessInfo.ThermalState = .nominal
    @Published var batteryLevel: Float = -1
    @Published var batteryState: UIDevice.BatteryState = .unknown

    private init() {
        self.deviceInfo = DeviceInfo.current()
        self.capabilities = DeviceCapabilities.detect()
        startMonitoring()
    }

    private func startMonitoring() {
        // Thermal state
        NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.thermalState = ProcessInfo.processInfo.thermalState
        }
        thermalState = ProcessInfo.processInfo.thermalState

        // Battery
        UIDevice.current.isBatteryMonitoringEnabled = true
        NotificationCenter.default.addObserver(
            forName: UIDevice.batteryLevelDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.batteryLevel = UIDevice.current.batteryLevel
        }
        NotificationCenter.default.addObserver(
            forName: UIDevice.batteryStateDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.batteryState = UIDevice.current.batteryState
        }
        batteryLevel = UIDevice.current.batteryLevel
        batteryState = UIDevice.current.batteryState
    }

    func refresh() {
        deviceInfo = DeviceInfo.current()
        capabilities = DeviceCapabilities.detect()
    }

    func canRunModel(_ spec: ModelSpec) -> Bool {
        let availableRAM = DeviceCapabilities.availableMemoryGB
        return availableRAM >= spec.estimatedRAMGB * 1.2 // 20% headroom
    }

    func recommendedContextLength(for model: ModelSpec) -> Int {
        let availableRAM = DeviceCapabilities.availableMemoryGB
        let modelRAM = model.estimatedRAMGB
        
        // Reserve RAM for OS and other apps
        let usableRAM = availableRAM - modelRAM - 1.5
        
        if usableRAM >= 4 { return 32768 }
        if usableRAM >= 2 { return 16384 }
        if usableRAM >= 1 { return 8192 }
        return 4096
    }
}

// MARK: - Device Info

struct DeviceInfo: Codable {
    let model: String
    let modelIdentifier: String
    let systemName: String
    let systemVersion: String
    let name: String
    let identifierForVendor: String?
    let totalMemoryGB: Double
    let processorCount: Int
    let isSimulator: Bool

    static func current() -> DeviceInfo {
        let device = Device.current
        return DeviceInfo(
            model: device.description,
            modelIdentifier: device.identifier,
            systemName: UIDevice.current.systemName,
            systemVersion: UIDevice.current.systemVersion,
            name: UIDevice.current.name,
            identifierForVendor: UIDevice.current.identifierForVendor?.uuidString,
            totalMemoryGB: Double(ProcessInfo.processInfo.physicalMemory) / (1024 * 1024 * 1024),
            processorCount: ProcessInfo.processInfo.processorCount,
            isSimulator: Device.current.isSimulator
        )
    }
}

// MARK: - Device Capabilities

struct DeviceCapabilities: Codable {
    let hasNeuralEngine: Bool
    let hasMetalGPU: Bool
    let metalGPUFamily: String
    let supportsBF16: Bool
    let supportsFP16: Bool
    let availableMemoryGB: Double
    let totalStorageGB: Double
    let freeStorageGB: Double
    let supportsBackgroundTasks: Bool
    let supportsLiveActivities: Bool
    let supportsAppIntents: Bool
    let supportsWidgets: Bool
    let supportsControlCenter: Bool
    let maxTextureSize: Int
    let maxComputeThreads: Int

    static func detect() -> DeviceCapabilities {
        let device = Device.current
        let processInfo = ProcessInfo.processInfo
        
        // Estimate available memory (conservative)
        let totalMemory = processInfo.physicalMemory
        let availableMemory = totalMemory - (processInfo.physicalMemory / 4) // Reserve 25% for OS
        
        return DeviceCapabilities(
            hasNeuralEngine: device.hasNeuralEngine,
            hasMetalGPU: true, // All iOS devices have Metal
            metalGPUFamily: MTLDevice.systemDefault()?.name ?? "Unknown",
            supportsBF16: device.supportsBF16,
            supportsFP16: device.supportsFP16,
            availableMemoryGB: Double(availableMemory) / (1024 * 1024 * 1024),
            totalStorageGB: getTotalStorageGB(),
            freeStorageGB: getFreeStorageGB(),
            supportsBackgroundTasks: true,
            supportsLiveActivities: true,
            supportsAppIntents: true,
            supportsWidgets: true,
            supportsControlCenter: true,
            maxTextureSize: MTLDevice.systemDefault()?.maxTextureSize ?? 16384,
            maxComputeThreads: MTLDevice.systemDefault()?.maxThreadsPerThreadgroup ?? 1024
        )
    }

    private static func getTotalStorageGB() -> Double {
        do {
            let attributes = try FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
            if let size = attributes[.systemSize] as? NSNumber {
                return size.doubleValue / (1024 * 1024 * 1024)
            }
        } catch {}
        return 0
    }

    private static func getFreeStorageGB() -> Double {
        do {
            let attributes = try FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
            if let free = attributes[.systemFreeSize] as? NSNumber {
                return free.doubleValue / (1024 * 1024 * 1024)
            }
        } catch {}
        return 0
    }
}