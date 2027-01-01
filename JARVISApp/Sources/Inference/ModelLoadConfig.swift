//
//  ModelLoadConfig.swift
//  JARVISApp
//
//  Advanced model loading configuration inspired by PocketPal.
//  Supports GPU layers, Flash Attention, KV cache quantization, speculative decoding,
//  memory mapping, memory locking, and other advanced llama.cpp options.
//

import Foundation
import Darwin
#if os(iOS) || os(visionOS)
import UIKit
import Metal
#elseif os(macOS)
import Metal
#endif

// MARK: - KV Cache Quantization

/// KV cache quantization type for memory efficiency.
public enum KVCacheType: String, CaseIterable, Sendable, Codable {
    case f16 = "f16"
    case q8_0 = "q8_0"
    case q4_0 = "q4_0"
    case q4_1 = "q4_1"
    case q5_0 = "q5_0"
    case q5_1 = "q5_1"

    /// Human-readable display name.
    public var displayName: String {
        switch self {
        case .f16: return "F16 (Full Precision)"
        case .q8_0: return "Q8_0 (8-bit)"
        case .q4_0: return "Q4_0 (4-bit)"
        case .q4_1: return "Q4_1 (4-bit +1)"
        case .q5_0: return "Q5_0 (5-bit)"
        case .q5_1: return "Q5_1 (5-bit +1)"
        }
    }

    /// Approximate memory savings vs F16.
    public var memoryReduction: Double {
        switch self {
        case .f16: return 1.0
        case .q8_0: return 0.5
        case .q4_0, .q4_1: return 0.25
        case .q5_0, .q5_1: return 0.3125
        }
    }

    /// Whether this quantization type is recommended for quality.
    public var isRecommended: Bool {
        switch self {
        case .f16, .q8_0:
            return true
        case .q4_0, .q4_1, .q5_0, .q5_1:
            return false
        }
    }

    /// llama.cpp command-line flag.
    public var llamaCppFlag: String {
        "--cache-type-k \(rawValue)"
    }
}

// MARK: - Flash Attention Mode

/// Flash Attention configuration mode.
public enum FlashAttentionMode: String, CaseIterable, Sendable, Codable {
    case auto = "auto"
    case enabled = "on"
    case disabled = "off"

    public var displayName: String {
        switch self {
        case .auto: return "Auto (Recommended)"
        case .enabled: return "Enabled"
        case .disabled: return "Disabled"
        }
    }

    public var llamaCppFlag: String? {
        switch self {
        case .auto: return nil
        case .enabled: return "--flash-attn"
        case .disabled: return "--no-flash-attn"
        }
    }
}

// MARK: - Speculative Decoding Config

/// Configuration for speculative decoding with a draft model.
public struct SpeculativeDecodingConfig: Sendable, Codable, Equatable {
    /// Whether speculative decoding is enabled.
    public let enabled: Bool

    /// Draft model identifier (e.g., "gemma-2-2b", "lfm2-350m").
    public let draftModelId: String?

    /// Maximum number of tokens to generate with draft model per step.
    public let maxDraftTokens: Int

    /// Acceptance threshold (0.0-1.0). Higher = more strict verification.
    public let acceptanceThreshold: Double

    /// Temperature for draft model (usually lower than main model).
    public let draftTemperature: Float

    /// Whether to use the draft model's own tokenizer.
    public let useDraftTokenizer: Bool

    /// Number of GPU layers for draft model (-1 = all, 0 = CPU).
    public let draftGpuLayers: Int

    /// Context length for draft model.
    public let draftContextLength: Int

    public init(
        enabled: Bool = false,
        draftModelId: String? = nil,
        maxDraftTokens: Int = 8,
        acceptanceThreshold: Double = 0.9,
        draftTemperature: Float = 0.1,
        useDraftTokenizer: Bool = true,
        draftGpuLayers: Int = -1,
        draftContextLength: Int = 2048
    ) {
        self.enabled = enabled
        self.draftModelId = draftModelId
        self.maxDraftTokens = maxDraftTokens
        self.acceptanceThreshold = acceptanceThreshold
        self.draftTemperature = draftTemperature
        self.useDraftTokenizer = useDraftTokenizer
        self.draftGpuLayers = draftGpuLayers
        self.draftContextLength = draftContextLength
    }

    public static let disabled = SpeculativeDecodingConfig(enabled: false)

    /// Recommended config for Gemma 2 2B draft model.
    public static let gemma2b = SpeculativeDecodingConfig(
        enabled: true,
        draftModelId: "gemma-2-2b-q4_k_m",
        maxDraftTokens: 8,
        acceptanceThreshold: 0.9,
        draftTemperature: 0.1,
        draftGpuLayers: -1,
        draftContextLength: 2048
    )

    /// Recommended config for LFM2 350M draft model.
    public static let lfm350m = SpeculativeDecodingConfig(
        enabled: true,
        draftModelId: "lfm2-350m-q4_k_m",
        maxDraftTokens: 12,
        acceptanceThreshold: 0.85,
        draftTemperature: 0.1,
        draftGpuLayers: -1,
        draftContextLength: 2048
    )
}

// MARK: - Advanced Model Load Config

/// Comprehensive model loading configuration (PocketPal-style).
/// Controls GPU offload, Flash Attention, KV cache, context, batching,
/// threading, speculative decoding, memory mapping, and vision options.
public struct ModelLoadConfig: Sendable, Codable, Equatable {
    // MARK: Core Context & GPU
    /// Context window size in tokens (2048-16384).
    /// Larger = more context, more memory.
    public let contextLength: Int

    /// GPU layers to offload to Metal.
    /// -1 = all layers (recommended for Metal)
    /// 0 = CPU only
    /// N = specific number of layers
    public let gpuLayers: Int

    /// Number of CPU threads for inference.
    /// 0 = auto-detect (recommended: min(cores, 6))
    public let threads: Int

    /// Batch size for prompt processing (prefill).
    /// Larger = faster prefill, more memory.
    public let batchSize: Int

    /// Micro-batch size for decoding (ubatch).
    /// Smaller = lower latency, higher = better throughput.
    public let uBatchSize: Int

    // MARK: Flash Attention & Attention
    /// Flash Attention mode (auto/on/off).
    /// Auto enables on supported hardware (Apple Silicon).
    public let flashAttention: FlashAttentionMode

    /// Use Flash Attention for cross-attention (vision models).
    public let flashAttentionCross: Bool

    // MARK: KV Cache
    /// KV cache quantization type.
    /// F16 = highest quality, Q4_0/Q8_0 = memory savings.
    public let kvCacheType: KVCacheType

    /// Enable KV cache quantization for both K and V.
    public let quantizeKvCache: Bool

    // MARK: Memory Management
    /// Use memory mapping (mmap) for faster model loading.
    /// Recommended: true for large models.
    public let useMmap: Bool

    /// Lock model pages in memory (mlock).
    /// Prevents swapping but uses more RAM.
    /// Recommended: false on iOS (let iOS manage memory).
    public let useMlock: Bool

    /// Reserve VRAM for system/UI (megabytes).
    /// Helps prevent jetsam on memory pressure.
    public let vramReservationMB: Int

    // MARK: Speculative Decoding
    /// Speculative decoding configuration.
    public let speculativeDecoding: SpeculativeDecodingConfig

    // MARK: Vision / Multimodal
    /// Maximum tokens for image encoding (vision models).
    /// Typical: 512 (128x128 patches) to 2048 (high-res).
    public let imageMaxTokens: Int

    /// Image preprocessing: max dimension for resizing.
    /// 0 = use model default.
    public let imageMaxDimension: Int

    // MARK: Advanced
    /// Enable NUMA-aware allocation (no effect on iOS, for Mac).
    public let numa: Bool

    /// Split model across multiple GPUs (no effect on iOS).
    public let tensorSplit: [Float]?

    /// Custom rope frequency base (for extended context).
    /// 0 = use model default.
    public let ropeFreqBase: Float

    /// Rope frequency scale (for extended context).
    /// 1.0 = default, >1.0 = extended context.
    public let ropeFreqScale: Float

    /// Yarn extrapolation factor (for extended context).
    /// 0 = disabled.
    public let yarnExtFactor: Float

    /// Yarn attention scale (for extended context).
    /// 1.0 = default.
    public let yarnAttnScale: Float

    /// Yarn beta fast (for extended context).
    public let yarnBetaFast: Float

    /// Yarn beta slow (for extended context).
    public let yarnBetaSlow: Float

    // MARK: - Initialization

    public init(
        contextLength: Int = 4096,
        gpuLayers: Int = -1,
        threads: Int = 0,
        batchSize: Int = 512,
        uBatchSize: Int = 512,
        flashAttention: FlashAttentionMode = .auto,
        flashAttentionCross: Bool = false,
        kvCacheType: KVCacheType = .f16,
        quantizeKvCache: Bool = false,
        useMmap: Bool = true,
        useMlock: Bool = false,
        vramReservationMB: Int = 512,
        speculativeDecoding: SpeculativeDecodingConfig = .disabled,
        imageMaxTokens: Int = 512,
        imageMaxDimension: Int = 0,
        numa: Bool = false,
        tensorSplit: [Float]? = nil,
        ropeFreqBase: Float = 0,
        ropeFreqScale: Float = 1.0,
        yarnExtFactor: Float = 0,
        yarnAttnScale: Float = 1.0,
        yarnBetaFast: Float = 32.0,
        yarnBetaSlow: Float = 1.0
    ) {
        self.contextLength = max(256, min(contextLength, 32768))
        self.gpuLayers = gpuLayers
        self.threads = max(0, min(threads, 16))
        self.batchSize = max(64, min(batchSize, 4096))
        self.uBatchSize = max(64, min(uBatchSize, batchSize))
        self.flashAttention = flashAttention
        self.flashAttentionCross = flashAttentionCross
        self.kvCacheType = kvCacheType
        self.quantizeKvCache = quantizeKvCache
        self.useMmap = useMmap
        self.useMlock = useMlock
        self.vramReservationMB = max(0, min(vramReservationMB, 4096))
        self.speculativeDecoding = speculativeDecoding
        self.imageMaxTokens = max(128, min(imageMaxTokens, 4096))
        self.imageMaxDimension = imageMaxDimension
        self.numa = numa
        self.tensorSplit = tensorSplit
        self.ropeFreqBase = ropeFreqBase
        self.ropeFreqScale = ropeFreqScale
        self.yarnExtFactor = yarnExtFactor
        self.yarnAttnScale = yarnAttnScale
        self.yarnBetaFast = yarnBetaFast
        self.yarnBetaSlow = yarnBetaSlow
    }

    // MARK: - Presets

    /// Default balanced configuration.
    public static let `default` = ModelLoadConfig()

    /// CPU-only configuration (no Metal).
    public static let cpuOnly = ModelLoadConfig(
        contextLength: 2048,
        gpuLayers: 0,
        batchSize: 256,
        uBatchSize: 256,
        flashAttention: .disabled,
        kvCacheType: .f16
    )

    /// Maximum performance configuration (all GPU, Flash Attention, large context).
    public static let maxPerformance = ModelLoadConfig(
        contextLength: 8192,
        gpuLayers: -1,
        batchSize: 1024,
        uBatchSize: 512,
        flashAttention: .enabled,
        flashAttentionCross: true,
        kvCacheType: .f16,
        useMmap: true,
        useMlock: false,
        vramReservationMB: 256,
        imageMaxTokens: 1024
    )

    /// Memory-efficient configuration (quantized KV cache, smaller context).
    public static let memoryEfficient = ModelLoadConfig(
        contextLength: 4096,
        gpuLayers: -1,
        batchSize: 512,
        uBatchSize: 256,
        flashAttention: .auto,
        kvCacheType: .q8_0,
        quantizeKvCache: true,
        useMmap: true,
        useMlock: false,
        vramReservationMB: 1024,
        imageMaxTokens: 256
    )

    /// Ultra-low memory configuration (4-bit KV cache, minimal context).
    public static let ultraLowMemory = ModelLoadConfig(
        contextLength: 2048,
        gpuLayers: 0,
        threads: 4,
        batchSize: 128,
        uBatchSize: 128,
        flashAttention: .disabled,
        kvCacheType: .q4_0,
        quantizeKvCache: true,
        useMmap: true,
        useMlock: false,
        vramReservationMB: 2048,
        imageMaxTokens: 128
    )

    /// Configuration optimized for speculative decoding.
    public static let speculativeOptimized = ModelLoadConfig(
        contextLength: 8192,
        gpuLayers: -1,
        batchSize: 1024,
        uBatchSize: 512,
        flashAttention: .enabled,
        kvCacheType: .f16,
        useMmap: true,
        vramReservationMB: 256,
        speculativeDecoding: .gemma2b,
        imageMaxTokens: 512
    )

    /// Configuration optimized for vision models.
    public static let visionOptimized = ModelLoadConfig(
        contextLength: 8192,
        gpuLayers: -1,
        batchSize: 1024,
        uBatchSize: 512,
        flashAttention: .enabled,
        flashAttentionCross: true,
        kvCacheType: .f16,
        useMmap: true,
        vramReservationMB: 256,
        imageMaxTokens: 2048,
        imageMaxDimension: 1024
    )

    /// Configuration optimized for long context (Yarn/RoPE scaling).
    public static let longContext = ModelLoadConfig(
        contextLength: 16384,
        gpuLayers: -1,
        batchSize: 1024,
        uBatchSize: 512,
        flashAttention: .enabled,
        kvCacheType: .q8_0,
        quantizeKvCache: true,
        useMmap: true,
        vramReservationMB: 256,
        ropeFreqScale: 2.0,
        yarnExtFactor: 1.0,
        yarnAttnScale: 1.0,
        imageMaxTokens: 512
    )

    // MARK: - Validation & Helpers

    /// Validate configuration for current device.
    public func validate(for device: DeviceCapabilities) -> ValidationResult {
        var warnings: [String] = []
        var errors: [String] = []

        // Context length validation
        if contextLength > device.maxContextLength {
            warnings.append("Context length \(contextLength) exceeds device maximum \(device.maxContextLength). Will be clamped.")
        }

        // GPU layers validation
        if gpuLayers > 0 && !device.supportsMetal {
            errors.append("GPU offload requested but Metal is not available on this device.")
        }
        if gpuLayers > device.maxGpuLayers {
            warnings.append("GPU layers \(gpuLayers) exceeds estimated maximum \(device.maxGpuLayers). Will offload all available.")
        }

        // Memory validation
        let estimatedMemory = estimateMemoryUsage(device: device)
        if estimatedMemory > device.availableMemoryMB {
            errors.append("Estimated memory usage (\(estimatedMemory) MB) exceeds available memory (\(device.availableMemoryMB) MB).")
        } else if estimatedMemory > device.availableMemoryMB * 0.8 {
            warnings.append("High memory usage (\(estimatedMemory) MB / \(device.availableMemoryMB) MB). May cause jetsam.")
        }

        // Batch size validation
        if batchSize > contextLength {
            warnings.append("Batch size (\(batchSize)) exceeds context length (\(contextLength)). Will be clamped.")
        }

        // Speculative decoding validation
        if speculativeDecoding.enabled {
            guard device.supportsSpeculativeDecoding else {
                errors.append("Speculative decoding requires at least 6GB RAM and Metal support.")
                return ValidationResult(isValid: errors.isEmpty, warnings: warnings, errors: errors)
            }
            if speculativeDecoding.draftModelId == nil {
                warnings.append("Speculative decoding enabled but no draft model specified.")
            }
        }

        // KV cache validation
        if kvCacheType != .f16 && !device.supportsQuantizedKVCache {
            warnings.append("Quantized KV cache (\(kvCacheType)) may not be fully optimized on this device.")
        }

        // Flash Attention validation
        if flashAttention == .enabled && !device.supportsFlashAttention {
            warnings.append("Flash Attention forced on but may not be supported. Consider 'Auto' mode.")
        }

        return ValidationResult(isValid: errors.isEmpty, warnings: warnings, errors: errors)
    }

    /// Estimate memory usage for this configuration.
    public func estimateMemoryUsage(device: DeviceCapabilities) -> Int {
        // Base model memory (from ModelInfo if available)
        let modelMemoryMB = device.modelSizeMB

        // Context/KV cache memory
        let kvCacheBytesPerToken = kvCacheBytesPerToken()
        let kvCacheMB = Double(contextLength) * kvCacheBytesPerToken / (1024 * 1024)

        // Activation memory (depends on batch size, layers)
        let activationMB = estimateActivationMemory()

        // Overhead
        let overheadMB = 256.0 // Framework, buffers, etc.

        return Int(modelMemoryMB + kvCacheMB + activationMB + overheadMB + Double(vramReservationMB))
    }

    private func kvCacheBytesPerToken() -> Double {
        // Approximate bytes per token for KV cache
        switch kvCacheType {
        case .f16: return 2.0 * 2.0 // K + V, 2 bytes each (FP16)
        case .q8_0: return 1.0 * 2.0 // 1 byte per weight
        case .q4_0, .q4_1: return 0.5 * 2.0
        case .q5_0, .q5_1: return 0.625 * 2.0
        }
    }

    private func estimateActivationMemory() -> Double {
        // Rough estimate: batch_size * hidden_size * num_layers * 2 bytes
        // This is very approximate; actual depends on model architecture
        return Double(batchSize) * 4096 * 32 * 2 / (1024 * 1024) // ~256MB for 512 batch
    }

    /// Convert to llama.cpp command-line arguments.
    public func toLlamaCppArgs(modelPath: String) -> [String] {
        var args: [String] = []

        args.append("-m")
        args.append(modelPath)

        args.append("-c")
        args.append("\(contextLength)")

        if gpuLayers >= 0 {
            args.append("-ngl")
            args.append("\(gpuLayers)")
        }

        if threads > 0 {
            args.append("-t")
            args.append("\(threads)")
        }

        args.append("-b")
        args.append("\(batchSize)")

        if uBatchSize != batchSize {
            args.append("-ub")
            args.append("\(uBatchSize)")
        }

        if let flag = flashAttention.llamaCppFlag {
            args.append(flag)
        }

        if flashAttentionCross {
            args.append("--flash-attn-cross")
        }

        args.append("--cache-type-k")
        args.append(kvCacheType.rawValue)

        if quantizeKvCache && kvCacheType != .f16 {
            args.append("--cache-type-v")
            args.append(kvCacheType.rawValue)
        }

        if !useMmap {
            args.append("--no-mmap")
        }

        if useMlock {
            args.append("--mlock")
        }

        if vramReservationMB > 0 {
            args.append("--vram")
            args.append("\(vramReservationMB)")
        }

        if numa {
            args.append("--numa")
        }

        if let split = tensorSplit {
            args.append("--tensor-split")
            args.append(split.map(String.init).joined(separator: ","))
        }

        if ropeFreqBase > 0 {
            args.append("--rope-freq-base")
            args.append("\(ropeFreqBase)")
        }

        if ropeFreqScale != 1.0 {
            args.append("--rope-scale")
            args.append("\(ropeFreqScale)")
        }

        if yarnExtFactor > 0 {
            args.append("--yarn-ext-factor")
            args.append("\(yarnExtFactor)")
            args.append("--yarn-attn-scale")
            args.append("\(yarnAttnScale)")
            args.append("--yarn-beta-fast")
            args.append("\(yarnBetaFast)")
            args.append("--yarn-beta-slow")
            args.append("\(yarnBetaSlow)")
        }

        return args
    }

    /// Create a copy with modified values.
    public func with(
        contextLength: Int? = nil,
        gpuLayers: Int? = nil,
        threads: Int? = nil,
        batchSize: Int? = nil,
        uBatchSize: Int? = nil,
        flashAttention: FlashAttentionMode? = nil,
        flashAttentionCross: Bool? = nil,
        kvCacheType: KVCacheType? = nil,
        quantizeKvCache: Bool? = nil,
        useMmap: Bool? = nil,
        useMlock: Bool? = nil,
        vramReservationMB: Int? = nil,
        speculativeDecoding: SpeculativeDecodingConfig? = nil,
        imageMaxTokens: Int? = nil,
        imageMaxDimension: Int? = nil
    ) -> ModelLoadConfig {
        return ModelLoadConfig(
            contextLength: contextLength ?? self.contextLength,
            gpuLayers: gpuLayers ?? self.gpuLayers,
            threads: threads ?? self.threads,
            batchSize: batchSize ?? self.batchSize,
            uBatchSize: uBatchSize ?? self.uBatchSize,
            flashAttention: flashAttention ?? self.flashAttention,
            flashAttentionCross: flashAttentionCross ?? self.flashAttentionCross,
            kvCacheType: kvCacheType ?? self.kvCacheType,
            quantizeKvCache: quantizeKvCache ?? self.quantizeKvCache,
            useMmap: useMmap ?? self.useMmap,
            useMlock: useMlock ?? self.useMlock,
            vramReservationMB: vramReservationMB ?? self.vramReservationMB,
            speculativeDecoding: speculativeDecoding ?? self.speculativeDecoding,
            imageMaxTokens: imageMaxTokens ?? self.imageMaxTokens,
            imageMaxDimension: imageMaxDimension ?? self.imageMaxDimension,
            numa: self.numa,
            tensorSplit: self.tensorSplit,
            ropeFreqBase: self.ropeFreqBase,
            ropeFreqScale: self.ropeFreqScale,
            yarnExtFactor: self.yarnExtFactor,
            yarnAttnScale: self.yarnAttnScale,
            yarnBetaFast: self.yarnBetaFast,
            yarnBetaSlow: self.yarnBetaSlow
        )
    }
}

// MARK: - Device Capabilities

/// Device capabilities for configuration validation.
public struct DeviceCapabilities: Sendable, Codable, Equatable {
    public let modelIdentifier: String // e.g., "iPhone17,2"
    public let systemVersion: String // e.g., "26.6"
    public let totalMemoryMB: Int
    public let availableMemoryMB: Int
    public let processorCount: Int
    public let supportsMetal: Bool
    public let metalDeviceName: String?
    public let supportsFlashAttention: Bool
    public let supportsQuantizedKVCache: Bool
    public let supportsSpeculativeDecoding: Bool
    public let maxContextLength: Int
    public let maxGpuLayers: Int
    public let modelSizeMB: Double // Currently loaded model size

    public init(
        modelIdentifier: String,
        systemVersion: String,
        totalMemoryMB: Int,
        availableMemoryMB: Int,
        processorCount: Int,
        supportsMetal: Bool,
        metalDeviceName: String? = nil,
        supportsFlashAttention: Bool = true,
        supportsQuantizedKVCache: Bool = true,
        supportsSpeculativeDecoding: Bool = true,
        maxContextLength: Int = 16384,
        maxGpuLayers: Int = 999,
        modelSizeMB: Double = 0
    ) {
        self.modelIdentifier = modelIdentifier
        self.systemVersion = systemVersion
        self.totalMemoryMB = totalMemoryMB
        self.availableMemoryMB = availableMemoryMB
        self.processorCount = processorCount
        self.supportsMetal = supportsMetal
        self.metalDeviceName = metalDeviceName
        self.supportsFlashAttention = supportsFlashAttention
        self.supportsQuantizedKVCache = supportsQuantizedKVCache
        self.supportsSpeculativeDecoding = supportsSpeculativeDecoding
        self.maxContextLength = maxContextLength
        self.maxGpuLayers = maxGpuLayers
        self.modelSizeMB = modelSizeMB
    }

    /// Create from current device.
    public static var current: DeviceCapabilities {
        #if os(iOS) || os(visionOS)
        let model = Self.hardwareIdentifier()
        let version = UIDevice.current.systemVersion
        let totalMemory = ProcessInfo.processInfo.physicalMemory / (1024 * 1024)
        let available = totalMemory // Simplified; real impl would check jetsam limits
        let cores = ProcessInfo.processInfo.activeProcessorCount
        let metal = MTLCreateSystemDefaultDevice() != nil
        let metalName = MTLCreateSystemDefaultDevice()?.name

        // Determine capabilities based on device
        let (maxCtx, maxLayers, speculative, flashAttn, quantKV) = Self.capabilitiesForModel(model)

        return DeviceCapabilities(
            modelIdentifier: model,
            systemVersion: version,
            totalMemoryMB: Int(totalMemory),
            availableMemoryMB: Int(available),
            processorCount: cores,
            supportsMetal: metal,
            metalDeviceName: metalName,
            supportsFlashAttention: flashAttn,
            supportsQuantizedKVCache: quantKV,
            supportsSpeculativeDecoding: speculative,
            maxContextLength: maxCtx,
            maxGpuLayers: maxLayers
        )
        #else
        return DeviceCapabilities(
            modelIdentifier: "Mac",
            systemVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            totalMemoryMB: Int(ProcessInfo.processInfo.physicalMemory / (1024 * 1024)),
            availableMemoryMB: Int(ProcessInfo.processInfo.physicalMemory / (1024 * 1024)),
            processorCount: ProcessInfo.processInfo.activeProcessorCount,
            supportsMetal: MTLCreateSystemDefaultDevice() != nil,
            metalDeviceName: MTLCreateSystemDefaultDevice()?.name,
            supportsFlashAttention: true,
            supportsQuantizedKVCache: true,
            supportsSpeculativeDecoding: true,
            maxContextLength: 32768,
            maxGpuLayers: 999,
            modelSizeMB: 0
        )
        #endif
    }

    private static func hardwareIdentifier() -> String {
        #if os(iOS) || os(visionOS)
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        return mirror.children.reduce(into: "") { partialResult, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            partialResult.append(Character(UnicodeScalar(UInt8(value))))
        }
        #else
        return "Mac"
        #endif
    }

    private static func capabilitiesForModel(_ model: String) -> (Int, Int, Bool, Bool, Bool) {
        // iPhone 17 Pro / iPhone17,2 / iPhone18,3 - 12GB RAM
        if model.contains("iPhone17,2") || model.contains("iPhone18,3") {
            return (16384, 999, true, true, true)
        }
        // iPhone 17 / iPhone 16 Pro / iPhone 15 Pro - 8GB RAM
        if model.contains("iPhone17,1") || model.contains("iPhone16,1") || model.contains("iPhone15,2") {
            return (16384, 999, true, true, true)
        }
        // iPhone 16 / 15 - 8GB RAM but base models
        if model.contains("iPhone16,2") || model.contains("iPhone15,3") || model.contains("iPhone15,4") {
            return (8192, 999, true, true, true)
        }
        // Older devices
        return (4096, 50, false, false, true)
    }
}

// MARK: - Validation Result

/// Result of configuration validation.
public struct ValidationResult: Sendable, Codable, Equatable {
    public let isValid: Bool
    public let warnings: [String]
    public let errors: [String]

    public var hasWarnings: Bool { !warnings.isEmpty }
    public var hasErrors: Bool { !errors.isEmpty }

    public init(isValid: Bool, warnings: [String], errors: [String]) {
        self.isValid = isValid
        self.warnings = warnings
        self.errors = errors
    }

    public static let valid = ValidationResult(isValid: true, warnings: [], errors: [])

    public func merged(with other: ValidationResult) -> ValidationResult {
        ValidationResult(
            isValid: isValid && other.isValid,
            warnings: warnings + other.warnings,
            errors: errors + other.errors
        )
    }
}

// MARK: - String Extensions

extension String {
    func truncatingCharacters(in set: CharacterSet) -> String {
        return self.trimmingCharacters(in: set)
    }
}