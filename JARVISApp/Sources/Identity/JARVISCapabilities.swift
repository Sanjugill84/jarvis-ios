import Foundation
import UIKit

/// Capability advertisement for JARVIS using OptionSet for efficient bitmask operations.
///
/// This struct defines all features and capabilities that JARVIS may support,
/// allowing runtime feature detection, conditional UI, and graceful degradation.
/// Each capability is a single bit in a 64-bit mask for O(1) checks.
///
/// ## Usage
/// ```swift
/// let caps: JARVISCapabilities = [.toolCalling, .reasoning, .voiceSTT]
/// if caps.contains(.toolCalling) { /* enable tool UI */ }
/// let missing = requiredCapabilities.subtracting(caps)
/// ```
///
/// - SeeAlso: `JARVISIdentity`, `JARVISConfiguration`, `JARVISDeviceCapabilities`
public struct JARVISCapabilities: OptionSet, Sendable, Codable, Hashable {

    // MARK: - Raw Value

    public let rawValue: UInt64

    public init(rawValue: UInt64) {
        self.rawValue = rawValue
    }

    // MARK: - Core Inference Capabilities

    /// Tool/function calling support (structured output, parallel calls).
    public static let toolCalling         = Self(rawValue: 1 << 0)

    /// Step-by-step reasoning / chain-of-thought (Qwen 3.5 thinking blocks).
    public static let reasoning           = Self(rawValue: 1 << 1)

    /// Vision/image understanding (multimodal models like Qwen 4B, Gemma 4).
    public static let vision              = Self(rawValue: 1 << 2)

    /// Speech-to-text (Whisper.cpp on-device).
    public static let voiceSTT            = Self(rawValue: 1 << 3)

    /// Text-to-speech (Kokoro/Phonon on-device).
    public static let voiceTTS            = Self(rawValue: 1 << 4)

    /// Combined multimodal: vision + voice STT + voice TTS.
    public static let multimodal          = Self(rawValue: 1 << 5)

    // MARK: - Advanced Inference Optimizations

    /// Speculative decoding with draft model (2x speedup target).
    public static let speculativeDecoding = Self(rawValue: 1 << 6)

    /// Flash Attention v2/v3 for memory-efficient attention.
    public static let flashAttention      = Self(rawValue: 1 << 7)

    /// KV cache quantization (q8_0, q4_0, F16).
    public static let kvCacheQuant        = Self(rawValue: 1 << 8)

    // MARK: - Apple Platform Integrations

    /// Apple Intelligence / Foundation Models framework integration.
    public static let appleIntelligence   = Self(rawValue: 1 << 9)

    /// WidgetKit support (home screen widgets).
    public static let widgetKit           = Self(rawValue: 1 << 10)

    /// Live Activities support (Dynamic Island, Lock Screen).
    public static let liveActivities      = Self(rawValue: 1 << 11)

    /// App Intents (Siri, Shortcuts, Spotlight, Control Center).
    public static let appIntents          = Self(rawValue: 1 << 12)

    /// Control Center controls.
    public static let controlCenter       = Self(rawValue: 1 << 13)

    /// App Shortcuts (voice-triggered, Action Button).
    public static let shortcuts           = Self(rawValue: 1 << 14)

    // MARK: - Infrastructure & Power User Features

    /// Secure Tailscale mesh sync (E2E encrypted).
    public static let secureSync          = Self(rawValue: 1 << 15)

    /// Benchmarking engine (PP, TG, memory, thermal, battery).
    public static let benchmarking        = Self(rawValue: 1 << 16)

    /// Hugging Face integration (search, download, gated models).
    public static let hfIntegration       = Self(rawValue: 1 << 17)

    // MARK: - Composite Capability Groups

    /// All voice-related capabilities.
    public static let voice: JARVISCapabilities = [.voiceSTT, .voiceTTS]

    /// All advanced inference optimizations.
    public static let advancedInference: JARVISCapabilities = [.speculativeDecoding, .flashAttention, .kvCacheQuant]

    /// All Apple platform integrations.
    public static let applePlatform: JARVISCapabilities = [.appleIntelligence, .widgetKit, .liveActivities, .appIntents, .controlCenter, .shortcuts]

    /// All core AI capabilities (tools, reasoning, vision, voice, multimodal).
    public static let coreAI: JARVISCapabilities = [.toolCalling, .reasoning, .vision, .voiceSTT, .voiceTTS, .multimodal]

    /// Minimum viable capabilities for basic chat.
    public static let minimumViable: JARVISCapabilities = [.toolCalling, .reasoning]

    // MARK: - Convenience Methods

    /// Returns true if all required capabilities are present.
    public func containsAll(_ capabilities: JARVISCapabilities) -> Bool {
        self.contains(capabilities)
    }

    /// Returns true if any of the required capabilities are present.
    public func containsAny(_ capabilities: JARVISCapabilities) -> Bool {
        !self.intersection(capabilities).isEmpty
    }

    /// Returns the missing capabilities from a required set.
    public func missing(_ required: JARVISCapabilities) -> JARVISCapabilities {
        required.subtracting(self)
    }

    /// Human-readable list of capability names.
    public var capabilityNames: [String] {
        var names: [String] = []
        if contains(.toolCalling)         { names.append("Tool Calling") }
        if contains(.reasoning)           { names.append("Reasoning") }
        if contains(.vision)              { names.append("Vision") }
        if contains(.voiceSTT)            { names.append("Voice STT") }
        if contains(.voiceTTS)            { names.append("Voice TTS") }
        if contains(.multimodal)          { names.append("Multimodal") }
        if contains(.speculativeDecoding) { names.append("Speculative Decoding") }
        if contains(.flashAttention)      { names.append("Flash Attention") }
        if contains(.kvCacheQuant)        { names.append("KV Cache Quant") }
        if contains(.appleIntelligence)   { names.append("Apple Intelligence") }
        if contains(.widgetKit)           { names.append("WidgetKit") }
        if contains(.liveActivities)      { names.append("Live Activities") }
        if contains(.appIntents)          { names.append("App Intents") }
        if contains(.controlCenter)       { names.append("Control Center") }
        if contains(.shortcuts)           { names.append("Shortcuts") }
        if contains(.secureSync)          { names.append("Secure Sync") }
        if contains(.benchmarking)        { names.append("Benchmarking") }
        if contains(.hfIntegration)       { names.append("HF Integration") }
        return names
    }

    /// Debug description listing all active capabilities.
    public var debugDescription: String {
        if isEmpty { return "JARVISCapabilities: none" }
        return "JARVISCapabilities: \(capabilityNames.joined(separator: ", "))"
    }
}

// MARK: - Device Capabilities Detection

/// Runtime device capability detection for iPhone hardware features.
///
/// This struct detects Metal, Neural Engine, RAM, and other hardware capabilities
/// to determine which models and features can run on the current device.
///
/// - Note: All detection happens at initialization; results are cached.
/// - Important: This runs on the current device (iOS), not the VM.
public struct JARVISDeviceCapabilities: Sendable, Codable, Hashable {

    // MARK: - Hardware Detection

    /// Total physical RAM in bytes.
    public let totalRAMBytes: UInt64

    /// Total physical RAM in GB (rounded to 1 decimal).
    public var totalRAMGB: Double {
        Double(totalRAMBytes) / (1024 * 1024 * 1024)
    }

    /// Whether Metal 3 is available (iPhone 12+ / A14+).
    public let hasMetal3: Bool

    /// Whether Metal Performance Shaders (MPS) is available.
    public let hasMPS: Bool

    /// Whether the Neural Engine is accessible via Core ML.
    public let hasNeuralEngine: Bool

    /// Neural Engine TOPS (trillion operations per second) if known.
    public let neuralEngineTOPS: Double?

    /// CPU core count (performance + efficiency).
    public let cpuCoreCount: Int

    /// Performance core count.
    public let performanceCoreCount: Int

    /// Efficiency core count.
    public let efficiencyCoreCount: Int

    /// GPU core count.
    public let gpuCoreCount: Int

    /// Device model identifier (e.g., "iPhone18,3" for iPhone 17 Pro).
    public let deviceModel: String

    /// Marketing name (e.g., "iPhone 17 Pro").
    public let deviceName: String

    /// iOS version (e.g., "26.6").
    public let iosVersion: String

    /// Whether running on simulator.
    public let isSimulator: Bool

    // MARK: - Derived Capabilities

    /// Maximum recommended model size in parameters (billions) for this device.
    public var maxModelSizeBillions: Int {
        let ramGB = totalRAMGB
        switch ramGB {
        case ..<4:   return 1   // 1B models only
        case 4..<6:  return 2   // 2B models
        case 6..<10: return 4   // 4B models
        case 10..<14: return 8  // 8B models
        default:     return 12  // 12B+ models
        }
    }

    /// Maximum recommended quantization for optimal quality/speed.
    public var recommendedQuantization: String {
        let ramGB = totalRAMGB
        switch ramGB {
        case ..<3:   return "Q2_K"     // Very constrained
        case 3..<5:  return "Q4_K_M"   // Standard mobile
        case 5..<8:  return "Q5_K_M"   // Higher quality
        case 8..<12: return "Q8_0"     // Near-lossless
        default:     return "F16"      // Full precision
        }
    }

    /// Whether the device can run Flash Attention efficiently.
    public var supportsFlashAttention: Bool {
        hasMetal3 && totalRAMGB >= 6
    }

    /// Whether the device can run speculative decoding.
    public var supportsSpeculativeDecoding: Bool {
        hasMetal3 && performanceCoreCount >= 2 && totalRAMGB >= 4
    }

    /// Whether the device can run vision models.
    public var supportsVisionModels: Bool {
        hasMetal3 && totalRAMGB >= 4
    }

    /// Whether the device can run voice STT (Whisper.cpp).
    public var supportsVoiceSTT: Bool {
        hasMetal3 && totalRAMGB >= 3
    }

    /// Whether the device can run voice TTS (Kokoro/Phonon).
    public var supportsVoiceTTS: Bool {
        hasMetal3 && totalRAMGB >= 2
    }

    /// Whether Apple Intelligence / Foundation Models is available.
    public var supportsAppleIntelligence: Bool {
        // Foundation Models requires iOS 18+ and Apple Silicon
        if #available(iOS 18.0, *) {
            return hasNeuralEngine && !isSimulator
        }
        return false
    }

    /// Whether WidgetKit is available (iOS 14+).
    public var supportsWidgetKit: Bool {
        if #available(iOS 14.0, *) { return true }
        return false
    }

    /// Whether Live Activities are available (iOS 16.1+).
    public var supportsLiveActivities: Bool {
        if #available(iOS 16.1, *) { return true }
        return false
    }

    /// Whether App Intents are available (iOS 16+).
    public var supportsAppIntents: Bool {
        if #available(iOS 16.0, *) { return true }
        return false
    }

    /// Whether Control Center controls are available (iOS 18+).
    public var supportsControlCenter: Bool {
        if #available(iOS 18.0, *) { return true }
        return false
    }

    // MARK: - Initialization

    /// Creates a device capabilities snapshot by querying the system.
    public init() {
        self.totalRAMBytes = ProcessInfo.processInfo.physicalMemory
        self.hasMetal3 = Self.detectMetal3()
        self.hasMPS = Self.detectMPS()
        self.hasNeuralEngine = Self.detectNeuralEngine()
        self.neuralEngineTOPS = Self.estimateNeuralEngineTOPS()
        self.cpuCoreCount = ProcessInfo.processInfo.activeProcessorCount
        self.performanceCoreCount = Self.detectPerformanceCores()
        self.efficiencyCoreCount = max(0, cpuCoreCount - performanceCoreCount)
        self.gpuCoreCount = Self.detectGPUCores()
        self.deviceModel = Self.getDeviceModel()
        self.deviceName = UIDevice.current.name
        self.iosVersion = UIDevice.current.systemVersion
        self.isSimulator = Self.isRunningOnSimulator()
    }

    /// Creates capabilities for testing with custom values.
    public init(
        totalRAMBytes: UInt64,
        hasMetal3: Bool,
        hasMPS: Bool,
        hasNeuralEngine: Bool,
        neuralEngineTOPS: Double?,
        cpuCoreCount: Int,
        performanceCoreCount: Int,
        gpuCoreCount: Int,
        deviceModel: String,
        deviceName: String,
        iosVersion: String,
        isSimulator: Bool
    ) {
        self.totalRAMBytes = totalRAMBytes
        self.hasMetal3 = hasMetal3
        self.hasMPS = hasMPS
        self.hasNeuralEngine = hasNeuralEngine
        self.neuralEngineTOPS = neuralEngineTOPS
        self.cpuCoreCount = cpuCoreCount
        self.performanceCoreCount = performanceCoreCount
        self.efficiencyCoreCount = max(0, cpuCoreCount - performanceCoreCount)
        self.gpuCoreCount = gpuCoreCount
        self.deviceModel = deviceModel
        self.deviceName = deviceName
        self.iosVersion = iosVersion
        self.isSimulator = isSimulator
    }

    // MARK: - Hardware Detection Helpers

    private static func detectMetal3() -> Bool {
        // Metal 3 requires A14+ (iPhone 12+) and iOS 16+
        if #available(iOS 16.0, *) {
            let device = MTLCreateSystemDefaultDevice()
            return device?.supportsFamily(.apple7) == true || device?.supportsFamily(.apple8) == true
        }
        return false
    }

    private static func detectMPS() -> Bool {
        #if canImport(MetalPerformanceShaders)
        return true
        #else
        return false
        #endif
    }

    private static func detectNeuralEngine() -> Bool {
        // Neural Engine present on A11+ (iPhone 8+/X+)
        // Check via Core ML availability
        #if canImport(CoreML)
        if #available(iOS 11.0, *) {
            // Core ML is available on iOS 11+, Neural Engine on A11+
            // Use a heuristic: devices with 3GB+ RAM typically have Neural Engine
            return ProcessInfo.processInfo.physicalMemory >= 3_000_000_000
        }
        return false
        #else
        return false
        #endif
    }

    private static func estimateNeuralEngineTOPS() -> Double? {
        // Rough estimates based on device generation
        let model = getDeviceModel()
        if model.hasPrefix("iPhone18") || model.hasPrefix("iPhone17") { // iPhone 16/17 series
            return 35.0
        } else if model.hasPrefix("iPhone16") || model.hasPrefix("iPhone15") { // iPhone 14/15 series
            return 35.0
        } else if model.hasPrefix("iPhone14") || model.hasPrefix("iPhone13") { // iPhone 12/13 series
            return 15.8
        } else if model.hasPrefix("iPhone12") || model.hasPrefix("iPhone11") { // iPhone 10/11 series
            return 5.0
        }
        return nil
    }

    private static func detectPerformanceCores() -> Int {
        // On Apple Silicon: typically 2-6 performance cores
        // Use sysctl for accurate count
        var count: Int32 = 0
        var size = MemoryLayout<Int32>.size
        sysctlbyname("hw.perflevel0.physicalcpu", &count, &size, nil, 0)
        return max(Int(count), 2) // At least 2 on modern iPhones
    }

    private static func detectGPUCores() -> Int {
        // Estimate GPU cores from device model
        let model = getDeviceModel()
        if model.hasPrefix("iPhone18") || model.hasPrefix("iPhone17") { return 6 } // Pro
        if model.hasPrefix("iPhone16") || model.hasPrefix("iPhone15") { return 5 } // Pro
        if model.hasPrefix("iPhone14") || model.hasPrefix("iPhone13") { return 4 } // Pro
        return 3 // Base models
    }

    private static func getDeviceModel() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let machineMirror = Mirror(reflecting: systemInfo.machine)
        let identifier = machineMirror.children.reduce("") { identifier, element in
            guard let value = element.value as? Int8, value != 0 else { return identifier }
            return identifier + String(UnicodeScalar(UInt8(value)))
        }
        return identifier
    }

    private static func isRunningOnSimulator() -> Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }

    // MARK: - Convenience

    /// Returns the JARVISCapabilities supported by this device.
    public func toJARVISCapabilities() -> JARVISCapabilities {
        var caps = JARVISCapabilities.minimumViable

        if supportsVisionModels { caps.insert(.vision) }
        if supportsVoiceSTT { caps.insert(.voiceSTT) }
        if supportsVoiceTTS { caps.insert(.voiceTTS) }
        if supportsVisionModels && supportsVoiceSTT && supportsVoiceTTS { caps.insert(.multimodal) }
        if supportsSpeculativeDecoding { caps.insert(.speculativeDecoding) }
        if supportsFlashAttention { caps.insert(.flashAttention) }
        if totalRAMGB >= 4 { caps.insert(.kvCacheQuant) } // KV quant needs some RAM
        if supportsAppleIntelligence { caps.insert(.appleIntelligence) }
        if supportsWidgetKit { caps.insert(.widgetKit) }
        if supportsLiveActivities { caps.insert(.liveActivities) }
        if supportsAppIntents { caps.insert(.appIntents) }
        if supportsControlCenter { caps.insert(.controlCenter) }
        if supportsAppIntents { caps.insert(.shortcuts) }
        // secureSync, benchmarking, hfIntegration are always available (software features)
        caps.insert(.secureSync)
        caps.insert(.benchmarking)
        caps.insert(.hfIntegration)

        return caps
    }

    /// Human-readable summary for diagnostics.
    public var summary: String {
        """
        Device: \(deviceName) (\(deviceModel))
        iOS: \(iosVersion)
        RAM: \(String(format: "%.1f", totalRAMGB)) GB
        CPU: \(cpuCoreCount) cores (\(performanceCoreCount)P + \(efficiencyCoreCount)E)
        GPU: \(gpuCoreCount) cores
        Metal 3: \(hasMetal3 ? "Yes" : "No")
        MPS: \(hasMPS ? "Yes" : "No")
        Neural Engine: \(hasNeuralEngine ? "Yes (\(neuralEngineTOPS.map { "\($0) TOPS" } ?? "Unknown TOPS"))" : "No")
        Max Model: \(maxModelSizeBillions)B
        Rec. Quant: \(recommendedQuantization)
        Simulator: \(isSimulator ? "Yes" : "No")
        """
    }
}

// MARK: - Import Metal for Detection

#if canImport(Metal)
import Metal
#endif

#if canImport(CoreML)
import CoreML
#endif