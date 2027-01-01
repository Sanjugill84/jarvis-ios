import Foundation
import Combine
import UIKit
import Metal
import MetalPerformanceShaders

/// Device capability registry for JARVIS
@MainActor
final class DeviceCapabilityRegistry: ObservableObject {
    static let shared = DeviceCapabilityRegistry()

    @Published var deviceInfo: NativeDeviceInfo
    @Published var capabilities: NativeDeviceCapabilities
    @Published var thermalState: ProcessInfo.ThermalState = .nominal
    @Published var batteryLevel: Float = -1
    @Published var batteryState: UIDevice.BatteryState = .unknown

    private init() {
        self.deviceInfo = NativeDeviceInfo.current()
        self.capabilities = NativeDeviceCapabilities.detect()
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
        deviceInfo = NativeDeviceInfo.current()
        capabilities = NativeDeviceCapabilities.detect()
    }

    func canRunModel(_ spec: ModelSpec) -> Bool {
        let availableRAM = capabilities.availableMemoryGB
        return availableRAM >= spec.estimatedRAMGB * 1.2 // 20% headroom
    }

    func recommendedContextLength(for model: ModelSpec) -> Int {
        let availableRAM = capabilities.availableMemoryGB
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

struct NativeDeviceInfo: Codable {
    let model: String
    let modelIdentifier: String
    let systemName: String
    let systemVersion: String
    let name: String
    let identifierForVendor: String?
    let totalMemoryGB: Double
    let processorCount: Int
    let isSimulator: Bool

    static func current() -> NativeDeviceInfo {
        var modelIdentifier = ""
        var modelName = ""
        
        var size = 0
        sysctlbyname("hw.machine", nil, &size, nil, 0)
        var machine = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.machine", &machine, &size, nil, 0)
        modelIdentifier = String(cString: machine)
        
        // Map common identifiers to model names
        let modelMap: [String: String] = [
            "iPhone17,2": "iPhone 17 Pro",
            "iPhone17,3": "iPhone 17 Pro Max",
            "iPhone17,4": "iPhone 17",
            "iPhone16,2": "iPhone 16 Pro",
            "iPhone16,3": "iPhone 16 Pro Max",
            "iPhone16,4": "iPhone 16",
            "iPhone15,2": "iPhone 15 Pro",
            "iPhone15,3": "iPhone 15 Pro Max",
            "iPhone15,4": "iPhone 15",
            "iPhone15,5": "iPhone 15 Plus",
        ]
        modelName = modelMap[modelIdentifier] ?? modelIdentifier
        
        let isSimulator = ProcessInfo.processInfo.isSimulator
        
        return NativeDeviceInfo(
            model: modelName,
            modelIdentifier: modelIdentifier,
            systemName: UIDevice.current.systemName,
            systemVersion: UIDevice.current.systemVersion,
            name: UIDevice.current.name,
            identifierForVendor: UIDevice.current.identifierForVendor?.uuidString,
            totalMemoryGB: Double(ProcessInfo.processInfo.physicalMemory) / (1024 * 1024 * 1024),
            processorCount: ProcessInfo.processInfo.processorCount,
            isSimulator: isSimulator
        )
    }
}

// MARK: - Device Capabilities

struct NativeDeviceCapabilities: Codable {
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

    static func detect() -> NativeDeviceCapabilities {
        let processInfo = ProcessInfo.processInfo
        
        // Estimate available memory (conservative)
        let totalMemory = processInfo.physicalMemory
        let availableMemory = totalMemory - (processInfo.physicalMemory / 4) // Reserve 25% for OS
        
        // Detect Neural Engine (available on A11+ / iPhone X+)
        let hasNeuralEngine = ProcessInfo.processInfo.physicalMemory >= 3_000_000_000 // 3GB+ typically has NE
        
        // Detect BF16/FP16 support based on device generation
        let supportsBF16 = ProcessInfo.processInfo.physicalMemory >= 4_000_000_000 // A14+ typically
        let supportsFP16 = true // All Metal devices support FP16
        
        return NativeDeviceCapabilities(
            hasNeuralEngine: hasNeuralEngine,
            hasMetalGPU: true, // All iOS devices have Metal
            metalGPUFamily: MTLCreateSystemDefaultDevice()?.name ?? "Unknown",
            supportsBF16: supportsBF16,
            supportsFP16: supportsFP16,
            availableMemoryGB: Double(availableMemory) / (1024 * 1024 * 1024),
            totalStorageGB: getTotalStorageGB(),
            freeStorageGB: getFreeStorageGB(),
            supportsBackgroundTasks: true,
            supportsLiveActivities: true,
            supportsAppIntents: true,
            supportsWidgets: true,
            supportsControlCenter: true,
            maxTextureSize: MTLCreateSystemDefaultDevice()?.maxTextureSize.width.width.width.width ?? 16384,
            maxComputeThreads: MTLCreateSystemDefaultDevice()?.maxThreadsPerThreadgroup.width ?? 1024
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

// MARK: - Model Specification

/// Minimal model specification used for capability checks.
struct ModelSpec: Codable, Sendable {
    let id: String
    let name: String
    let estimatedRAMGB: Double

    init(id: String = "", name: String = "", estimatedRAMGB: Double) {
        self.id = id
        self.name = name
        self.estimatedRAMGB = estimatedRAMGB
    }
}
