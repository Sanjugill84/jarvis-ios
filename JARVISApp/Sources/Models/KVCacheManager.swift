import Foundation

// MARK: - KV Cache Type

/// KV cache quantization type for llama.cpp.
public enum KVCacheManagerCacheType: String, CaseIterable, Sendable, Codable, Hashable {
    case f16  = "f16"   // Full precision (default)
    case q8_0 = "q8_0"  // 8-bit quantized (half size)
    case q4_0 = "q4_0"  // 4-bit quantized (quarter size)
    case q4_1 = "q4_1"  // 4-bit with higher accuracy
    case q5_0 = "q5_0"  // 5-bit quantized
    case q5_1 = "q5_1"  // 5-bit with higher accuracy

    public var displayName: String {
        switch self {
        case .f16:  return "FP16 (Full Precision)"
        case .q8_0: return "Q8_0 (8-bit, 50% size)"
        case .q4_0: return "Q4_0 (4-bit, 25% size)"
        case .q4_1: return "Q4_1 (4-bit, improved)"
        case .q5_0: return "Q5_0 (5-bit)"
        case .q5_1: return "Q5_1 (5-bit, improved)"
        }
    }

    public var shortName: String {
        rawValue.uppercased()
    }

    /// Size multiplier relative to FP16.
    public var sizeMultiplier: Double {
        switch self {
        case .f16:  return 1.0
        case .q8_0: return 0.5
        case .q4_0: return 0.25
        case .q4_1: return 0.28
        case .q5_0: return 0.31
        case .q5_1: return 0.34
        }
    }

    /// Memory savings percentage vs FP16.
    public var memorySavingsPercent: Int {
        Int((1.0 - sizeMultiplier) * 100)
    }

    /// Quality impact score (1-10, 10 = no impact).
    public var qualityScore: Int {
        switch self {
        case .f16:  return 10
        case .q8_0: return 9
        case .q5_1: return 8
        case .q5_0: return 7
        case .q4_1: return 7
        case .q4_0: return 6
        }
    }

    /// Speed impact score (1-10, 10 = fastest).
    public var speedScore: Int {
        switch self {
        case .f16:  return 6
        case .q8_0: return 8
        case .q5_1: return 8
        case .q5_0: return 9
        case .q4_1: return 9
        case .q4_0: return 10
        }
    }

    /// Whether this type is recommended for general use.
    public var isRecommended: Bool {
        self == .f16 || self == .q8_0 || self == .q4_0
    }

    /// Minimum llama.cpp version required.
    public var minLlamaCppVersion: String {
        switch self {
        case .f16:  return "b2560"
        case .q8_0: return "b2560"
        case .q4_0: return "b2560"
        case .q4_1: return "b3000"
        case .q5_0: return "b3000"
        case .q5_1: return "b3000"
        }
    }

    /// llama.cpp command line flag.
    public var llamaCppFlag: String {
        "--cache-type-k \(rawValue)"
    }
}

// MARK: - KV Cache Configuration

/// Configuration for KV cache quantization.
public struct KVCacheConfig: Sendable, Codable, Hashable {
    public let type: KVCacheManagerCacheType
    public let contextLength: Int
    public let modelParameterCount: Double // in billions
    public let modelQuantization: QuantizationFormat

    public init(
        type: KVCacheManagerCacheType,
        contextLength: Int,
        modelParameterCount: Double,
        modelQuantization: QuantizationFormat
    ) {
        self.type = type
        self.contextLength = contextLength
        self.modelParameterCount = modelParameterCount
        self.modelQuantization = modelQuantization
    }

    /// Estimated KV cache size in MB.
    public var estimatedSizeMB: Double {
        // Formula: 2 * layers * context * hidden_size * bytes_per_param * size_multiplier
        // Simplified: ~2 * params_B * context_K * 2.5 * multiplier MB
        let baseSizeMB = 2.0 * modelParameterCount * (Double(contextLength) / 1024.0) * 2.5
        return baseSizeMB * type.sizeMultiplier
    }

    /// Estimated KV cache size in GB.
    public var estimatedSizeGB: Double {
        estimatedSizeMB / 1024.0
    }

    /// Memory savings vs FP16 in MB.
    public var savingsMB: Double {
        let f16Size = 2.0 * modelParameterCount * (Double(contextLength) / 1024.0) * 2.5
        return f16Size - estimatedSizeMB
    }

    /// Memory savings percentage.
    public var savingsPercent: Int {
        type.memorySavingsPercent
    }
}

// MARK: - Quality Impact

/// Quality impact assessment for KV cache quantization.
public struct KVCacheQualityImpact: Sendable, Codable, Hashable {
    public let type: KVCacheManagerCacheType
    public let perplexityIncrease: Double // Percentage
    public let coherenceLoss: String
    public let recommendedMaxContext: Int
    public let warningLevel: WarningLevel
    public let qualityScore: Int

    public enum WarningLevel: String, Sendable, Codable {
        case none       = "none"
        case low        = "low"
        case moderate   = "moderate"
        case high       = "high"
        case severe     = "severe"
    }

    public static let all: [KVCacheQualityImpact] = [
        KVCacheQualityImpact(
            type: .f16,
            perplexityIncrease: 0.0,
            coherenceLoss: "None",
            recommendedMaxContext: 32768,
            warningLevel: .none,
            qualityScore: 10
        ),
        KVCacheQualityImpact(
            type: .q8_0,
            perplexityIncrease: 0.1,
            coherenceLoss: "Negligible",
            recommendedMaxContext: 32768,
            warningLevel: .none,
            qualityScore: 9
        ),
        KVCacheQualityImpact(
            type: .q4_0,
            perplexityIncrease: 1.5,
            coherenceLoss: "Minor on very long contexts (>16K)",
            recommendedMaxContext: 16384,
            warningLevel: .low,
            qualityScore: 6
        ),
        KVCacheQualityImpact(
            type: .q4_1,
            perplexityIncrease: 1.0,
            coherenceLoss: "Very minor",
            recommendedMaxContext: 16384,
            warningLevel: .low,
            qualityScore: 7
        ),
        KVCacheQualityImpact(
            type: .q5_0,
            perplexityIncrease: 0.5,
            coherenceLoss: "Negligible",
            recommendedMaxContext: 32768,
            warningLevel: .none,
            qualityScore: 7
        ),
        KVCacheQualityImpact(
            type: .q5_1,
            perplexityIncrease: 0.3,
            coherenceLoss: "Negligible",
            recommendedMaxContext: 32768,
            warningLevel: .none,
            qualityScore: 8
        ),
    ]

    public static func impact(for type: KVCacheManagerCacheType) -> KVCacheQualityImpact {
        all.first { $0.type == type } ?? all[0]
    }
}

// MARK: - Auto-Selection Logic

/// Automatic KV cache type selection based on model and device.
@MainActor
public final class KVCacheManager: ObservableObject, Sendable {
    public static let shared = KVCacheManager()

    @Published public private(set) var deviceRAMGB: Double = 8.0
    @Published public private(set) var currentConfig: KVCacheConfig?

    private init() {
        updateDeviceRAM()
    }

    public func updateDeviceRAM(_ ramGB: Double? = nil) {
        if let ram = ramGB {
            deviceRAMGB = ram
        } else {
            deviceRAMGB = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
        }
    }

    /// Auto-select best KV cache type for given model and context.
    public func autoSelectKVCacheManagerCacheType(
        modelParameterCount: Double,
        modelQuantization: QuantizationFormat,
        contextLength: Int,
        availableRAMGB: Double? = nil
    ) -> KVCacheManagerCacheType {
        let ram = availableRAMGB ?? deviceRAMGB
        let modelSizeGB = modelParameterCount * 2.0 * (1.0 - modelQuantization.bitsPerParameter / 16.0) // Rough model size
        let modelRAMGB = modelSizeGB * 1.1 // With overhead

        // Available RAM for KV cache
        let kvBudgetGB = ram * 0.8 - modelRAMGB // 80% of RAM minus model
        let kvBudgetMB = kvBudgetGB * 1024

        // Try each type from highest quality to lowest
        let candidates: [KVCacheManagerCacheType] = [.f16, .q8_0, .q5_1, .q5_0, .q4_1, .q4_0]

        for type in candidates {
            let config = KVCacheConfig(
                type: type,
                contextLength: contextLength,
                modelParameterCount: modelParameterCount,
                modelQuantization: modelQuantization
            )

            if config.estimatedSizeMB <= kvBudgetMB {
                // Check quality constraints
                let impact = KVCacheQualityImpact.impact(for: type)
                if contextLength <= impact.recommendedMaxContext || type == .f16 {
                    return type
                }
            }
        }

        // Fallback to most aggressive that fits
        return .q4_0
    }

    /// Get all viable KV cache types with details.
    public static func getViableKVCacheManagerCacheTypes(
        modelParameterCount: Double,
        modelQuantization: QuantizationFormat,
        contextLength: Int,
        availableRAMGB: Double
    ) -> [KVCacheOption] {
        let ram = availableRAMGB
        let modelSizeGB = modelParameterCount * 2.0 * (1.0 - modelQuantization.bitsPerParameter / 16.0)
        let modelRAMGB = modelSizeGB * 1.1
        let kvBudgetGB = max(0, ram * 0.8 - modelRAMGB)
        let kvBudgetMB = kvBudgetGB * 1024

        return KVCacheManagerCacheType.allCases.compactMap { type in
            let config = KVCacheConfig(
                type: type,
                contextLength: contextLength,
                modelParameterCount: modelParameterCount,
                modelQuantization: modelQuantization
            )
            let impact = KVCacheQualityImpact.impact(for: type)
            let fits = config.estimatedSizeMB <= kvBudgetMB
            let contextOK = contextLength <= impact.recommendedMaxContext || type == .f16

            return KVCacheOption(
                type: type,
                config: config,
                impact: impact,
                fitsInBudget: fits,
                contextOK: contextOK,
                isRecommended: type.isRecommended && fits && contextOK
            )
        }
    }

    /// Instance method that uses device RAM.
    public func getViableKVCacheManagerCacheTypes(
        modelParameterCount: Double,
        modelQuantization: QuantizationFormat,
        contextLength: Int
    ) -> [KVCacheOption] {
        Self.getViableKVCacheManagerCacheTypes(
            modelParameterCount: modelParameterCount,
            modelQuantization: modelQuantization,
            contextLength: contextLength,
            availableRAMGB: deviceRAMGB
        )
    }

    /// Set current KV cache config (persists to UserDefaults).
    public func setCurrentConfig(_ config: KVCacheConfig) {
        currentConfig = config
        UserDefaults.standard.set(config.type.rawValue, forKey: "jarvis.kvCacheType")
        UserDefaults.standard.set(config.contextLength, forKey: "jarvis.kvCacheContextLength")
    }

    /// Load saved config.
    public func loadSavedConfig() -> KVCacheConfig? {
        guard let typeRaw = UserDefaults.standard.string(forKey: "jarvis.kvCacheType"),
              let type = KVCacheManagerCacheType(rawValue: typeRaw) else { return nil }
        let contextLength = UserDefaults.standard.integer(forKey: "jarvis.kvCacheContextLength")
        // Need model info to reconstruct - return partial
        return nil
    }

    /// Get llama.cpp flags for current config.
    public func getLlamaCppFlags(for config: KVCacheConfig) -> [String] {
        var flags = [config.type.llamaCppFlag]
        if config.contextLength > 0 {
            flags.append("--ctx-size \(config.contextLength)")
        }
        return flags
    }
}

/// KV cache option with full details for UI.
public struct KVCacheOption: Sendable, Codable, Hashable {
    public let type: KVCacheManagerCacheType
    public let config: KVCacheConfig
    public let impact: KVCacheQualityImpact
    public let fitsInBudget: Bool
    public let contextOK: Bool
    public let isRecommended: Bool

    public var status: Status {
        if !fitsInBudget { return .exceedsBudget }
        if !contextOK { return .contextWarning }
        if isRecommended { return .recommended }
        return .viable
    }

    public enum Status: String, Sendable, Codable {
        case recommended = "recommended"
        case viable = "viable"
        case contextWarning = "context_warning"
        case exceedsBudget = "exceeds_budget"
    }

    public var statusDescription: String {
        switch status {
        case .recommended: return "⭐ Recommended"
        case .viable: return "✓ Viable"
        case .contextWarning: return "⚠️ Context limit"
        case .exceedsBudget: return "❌ Exceeds RAM budget"
        }
    }

    public var detailText: String {
        var parts: [String] = []
        parts.append("Size: \(String(format: "%.1f", config.estimatedSizeMB)) MB")
        parts.append("Savings: \(config.savingsPercent)% vs FP16")
        parts.append("Quality: \(impact.qualityScore)/10")
        parts.append("Speed: \(type.speedScore)/10")
        if !contextOK {
            parts.append("⚠️ Context > \(impact.recommendedMaxContext) may degrade quality")
        }
        return parts.joined(separator: " • ")
    }
}

// MARK: - Comparison View Data

/// Side-by-side KV cache comparison for a specific configuration.
public struct KVCacheComparison: Sendable, Codable, Hashable {
    public let modelName: String
    public let parameterCount: Double
    public let quantization: QuantizationFormat
    public let contextLength: Int
    public let availableRAMGB: Double
    public let options: [KVCacheOption]

    public static func compare(
        modelName: String,
        parameterCount: Double,
        quantization: QuantizationFormat,
        contextLength: Int,
        availableRAMGB: Double
    ) -> KVCacheComparison {
        let options = KVCacheManager.getViableKVCacheManagerCacheTypes(
            modelParameterCount: parameterCount,
            modelQuantization: quantization,
            contextLength: contextLength,
            availableRAMGB: availableRAMGB
        )
        return KVCacheComparison(
            modelName: modelName,
            parameterCount: parameterCount,
            quantization: quantization,
            contextLength: contextLength,
            availableRAMGB: availableRAMGB,
            options: options
        )
    }

    public var recommendedOption: KVCacheOption? {
        options.first { $0.isRecommended }
    }

    public var bestQualityOption: KVCacheOption? {
        options.filter { $0.fitsInBudget && $0.contextOK }.max { $0.type.qualityScore < $1.type.qualityScore }
    }

    public var bestSpeedOption: KVCacheOption? {
        options.filter { $0.fitsInBudget }.max { $0.type.speedScore < $1.type.speedScore }
    }

    public var mostSavingsOption: KVCacheOption? {
        options.filter { $0.fitsInBudget }.max { $0.config.savingsMB < $1.config.savingsMB }
    }
}

// MARK: - Model Load Config Integration

/// Extended model load config with KV cache settings.
public struct KVCacheModelLoadConfig: Sendable, Codable, Hashable {
    public let gpuLayers: Int
    public let flashAttention: FlashAttentionMode
    public let kvCacheType: KVCacheManagerCacheType
    public let contextLength: Int
    public let batchSize: Int
    public let uBatchSize: Int
    public let cpuThreads: Int
    public let speculativeDecoding: SpeculativeDecodingConfig
    public let draftModel: String?
    public let memoryMapping: Bool
    public let memoryLock: Bool
    public let imageMaxTokens: Int

    public enum FlashAttentionMode: String, CaseIterable, Sendable, Codable {
        case auto = "auto"
        case on = "on"
        case off = "off"
    }

    public struct SpeculativeDecodingConfig: Sendable, Codable, Hashable {
        public let enabled: Bool
        public let draftModelPath: String?
        public let numDraftTokens: Int

        public static let disabled = SpeculativeDecodingConfig(enabled: false, draftModelPath: nil, numDraftTokens: 0)
        public static let `default` = SpeculativeDecodingConfig(enabled: true, draftModelPath: nil, numDraftTokens: 5)

        public init(enabled: Bool, draftModelPath: String?, numDraftTokens: Int) {
            self.enabled = enabled
            self.draftModelPath = draftModelPath
            self.numDraftTokens = numDraftTokens
        }

        public init(enabled: Bool) {
            self.enabled = enabled
            self.draftModelPath = nil
            self.numDraftTokens = enabled ? 5 : 0
        }
    }

    public static let `default` = KVCacheModelLoadConfig(
        gpuLayers: -1,
        flashAttention: .auto,
        kvCacheType: .f16,
        contextLength: 4096,
        batchSize: 512,
        uBatchSize: 512,
        cpuThreads: 4,
        speculativeDecoding: .disabled,
        draftModel: nil,
        memoryMapping: true,
        memoryLock: false,
        imageMaxTokens: 512
    )

    public func llamaCppArguments() -> [String] {
        var args = [
            "--n-gpu-layers", "\(gpuLayers)",
            "--ctx-size", "\(contextLength)",
            "--batch-size", "\(batchSize)",
            "--ubatch-size", "\(uBatchSize)",
            "--threads", "\(cpuThreads)",
            kvCacheType.llamaCppFlag
        ]

        switch flashAttention {
        case .auto: args.append("--flash-attn")
        case .on: args.append("--flash-attn")
        case .off: break
        }

        if memoryMapping { args.append("--mmap") }
        if memoryLock { args.append("--mlock") }
        if speculativeDecoding.enabled, let draft = speculativeDecoding.draftModelPath ?? draftModel {
            args.append("--draft-model")
            args.append(draft)
            args.append("--draft-max")
            args.append("\(speculativeDecoding.numDraftTokens)")
        }

        return args
    }
}

// MARK: - Integration with QuantizationFormat

// Note: QuantizationFormat is defined in ModelCatalog.swift
// We need to add a bitsPerParameter property there, but it's already there
// Extension for convenience:
extension QuantizationFormat {
    var bitsPerParameter: Double {
        // Defined in ModelCatalog.swift
        switch self {
        case .q2K: return 2.5
        case .q3KM: return 3.4
        case .q4KM: return 4.5
        case .q5KM: return 5.5
        case .q6K: return 6.5
        case .q8_0: return 8.5
        case .iq4XS: return 4.25
        case .iq4NL: return 4.5
        case .iq3XXS: return 3.0
        case .f16: return 16
        case .f32: return 32
        }
    }
}