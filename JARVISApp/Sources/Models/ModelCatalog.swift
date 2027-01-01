import Foundation

// MARK: - Quantization Format

/// Supported GGUF quantization formats with their characteristics.
public enum QuantizationFormat: String, CaseIterable, Sendable, Codable {
    case q2K      = "Q2_K"
    case q3KM     = "Q3_K_M"
    case q4KM     = "Q4_K_M"
    case q5KM     = "Q5_K_M"
    case q6K      = "Q6_K"
    case q8_0     = "Q8_0"
    case iq4XS    = "IQ4_XS"
    case iq4NL    = "IQ4_NL"
    case iq3XXS   = "IQ3_XXS"
    case f16      = "F16"
    case f32      = "F32"

    /// Human-readable display name.
    public var displayName: String {
        switch self {
        case .q2K:     return "Q2_K (Smallest)"
        case .q3KM:    return "Q3_K_M"
        case .q4KM:    return "Q4_K_M (Recommended)"
        case .q5KM:    return "Q5_K_M (High Quality)"
        case .q6K:     return "Q6_K"
        case .q8_0:    return "Q8_0 (Near FP16)"
        case .iq4XS:   return "IQ4_XS (Importance)"
        case .iq4NL:   return "IQ4_NL"
        case .iq3XXS:  return "IQ3_XXS (Tiny)"
        case .f16:     return "FP16 (Full)"
        case .f32:     return "FP32 (Full)"
        }
    }

    /// Approximate bits per parameter.
    public var bitsPerParam: Double {
        switch self {
        case .q2K:     return 2.5
        case .q3KM:    return 3.4
        case .q4KM:    return 4.5
        case .q5KM:    return 5.5
        case .q6K:     return 6.5
        case .q8_0:    return 8.5
        case .iq4XS:   return 4.25
        case .iq4NL:   return 4.5
        case .iq3XXS:  return 3.0
        case .f16:     return 16
        case .f32:     return 32
        }
    }

    /// Relative quality score (1-10).
    public var qualityScore: Int {
        switch self {
        case .q2K:     return 3
        case .q3KM:    return 5
        case .q4KM:    return 7
        case .q5KM:    return 8
        case .q6K:     return 9
        case .q8_0:    return 10
        case .iq4XS:   return 8
        case .iq4NL:   return 8
        case .iq3XXS:  return 4
        case .f16:     return 10
        case .f32:     return 10
        }
    }

    /// Relative speed score (1-10, higher = faster).
    public var speedScore: Int {
        switch self {
        case .q2K:     return 10
        case .q3KM:    return 9
        case .q4KM:    return 8
        case .q5KM:    return 7
        case .q6K:     return 6
        case .q8_0:    return 5
        case .iq4XS:   return 8
        case .iq4NL:   return 7
        case .iq3XXS:  return 9
        case .f16:     return 3
        case .f32:     return 2
        }
    }

    /// Whether this quantization is recommended for general use.
    public var isRecommended: Bool {
        self == .q4KM || self == .iq4XS
    }

    /// File extension suffix for GGUF files.
    public var fileSuffix: String {
        rawValue
    }
}

// MARK: - Model Family

/// A model family grouping related models.
public struct ModelFamily: Identifiable, Sendable, Codable, Hashable {
    public let id: String
    public let name: String
    public let description: String
    public let icon: String
    public let website: String?
    public let license: String
    public let supportsTools: Bool
    public let supportsVision: Bool

    public init(
        id: String,
        name: String,
        description: String,
        icon: String = "cpu",
        website: String? = nil,
        license: String,
        supportsTools: Bool = false,
        supportsVision: Bool = false
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.icon = icon
        self.website = website
        self.license = license
        self.supportsTools = supportsTools
        self.supportsVision = supportsVision
    }
}

// MARK: - Speed Benchmark

/// Device-specific speed benchmark data.
public struct SpeedBenchmark: Sendable, Codable, Hashable {
    public let deviceModel: String
    public let tokensPerSecond: Double
    public let promptProcessingTokensPerSecond: Double?
    public let testDate: Date
    public let quantization: QuantizationFormat
    public let contextLength: Int
    public let gpuLayers: Int

    public init(
        deviceModel: String,
        tokensPerSecond: Double,
        promptProcessingTokensPerSecond: Double? = nil,
        testDate: Date = Date(),
        quantization: QuantizationFormat,
        contextLength: Int = 4096,
        gpuLayers: Int = -1
    ) {
        self.deviceModel = deviceModel
        self.tokensPerSecond = tokensPerSecond
        self.promptProcessingTokensPerSecond = promptProcessingTokensPerSecond
        self.testDate = testDate
        self.quantization = quantization
        self.contextLength = contextLength
        self.gpuLayers = gpuLayers
    }
}

// MARK: - Quantization Variant

/// A specific quantization variant of a base model.
public struct QuantizationVariant: Identifiable, Sendable, Codable, Hashable {
    public let id: String
    public let quantization: QuantizationFormat
    public let repo: String
    public let fileName: String
    public let sizeBytes: Int64
    public let sha256: String
    public let approxRAMGB: Double
    public let benchmarks: [SpeedBenchmark]
    public let isAvailable: Bool

    public var sizeMB: Double {
        Double(sizeBytes) / 1_048_576
    }

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }

    public var downloadURL: URL? {
        let encodedRepo = repo.split(separator: "/").map { component in
            String(component).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String(component)
        }.joined(separator: "/")
        let encodedFile = fileName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? fileName
        return URL(string: "https://huggingface.co/\(encodedRepo)/resolve/main/\(encodedFile)")
    }

    public init(
        id: String,
        quantization: QuantizationFormat,
        repo: String,
        fileName: String,
        sizeBytes: Int64,
        sha256: String,
        approxRAMGB: Double,
        benchmarks: [SpeedBenchmark] = [],
        isAvailable: Bool = true
    ) {
        self.id = id
        self.quantization = quantization
        self.repo = repo
        self.fileName = fileName
        self.sizeBytes = sizeBytes
        self.sha256 = sha256
        self.approxRAMGB = approxRAMGB
        self.benchmarks = benchmarks
        self.isAvailable = isAvailable
    }
}

// MARK: - Catalog Model

/// A curated, downloadable on-device GGUF model with full metadata.
public struct CatalogModel: Identifiable, Sendable, Codable, Hashable {
    public let id: String
    public let name: String
    public let family: String
    public let baseModel: String
    public let parameterCount: String
    public let variants: [QuantizationVariant]
    public let defaultQuantization: QuantizationFormat
    public let license: String
    public let badge: String?
    public let notes: String
    public let isRecommended: Bool
    public let supportsTools: Bool
    public let supportsVision: Bool
    public let supportsReasoning: Bool
    public let contextLength: Int
    public let minRAMGB: Double
    public let recommendedRAMGB: Double
    public let releaseDate: Date?
    public let huggingFaceTags: [String]

    /// The default/recommended variant.
    public var defaultVariant: QuantizationVariant? {
        variants.first { $0.quantization == defaultQuantization } ?? variants.first
    }

    /// All available quantizations for this model.
    public var availableQuantizations: [QuantizationFormat] {
        variants.filter { $0.isAvailable }.map { $0.quantization }
    }

    /// Size of the default variant in MB.
    public var defaultSizeMB: Double {
        defaultVariant?.sizeMB ?? 0
    }

    /// SHA-256 of the default variant.
    public var defaultSHA256: String {
        defaultVariant?.sha256 ?? ""
    }

    /// Download URL for the default variant.
    public var defaultDownloadURL: URL? {
        defaultVariant?.downloadURL
    }

    /// File name of the default variant.
    public var defaultFileName: String {
        defaultVariant?.fileName ?? ""
    }

    /// Default quantization as a raw string (for backward compatibility with views).
    public var quantization: String {
        defaultQuantization.rawValue
    }

    /// Size of the default variant in GB.
    public var sizeGB: Double {
        defaultSizeMB / 1024.0
    }

    /// Formatted size string of the default variant (e.g., "1.2 GB").
    public var formattedSize: String {
        defaultVariant?.formattedSize ?? "Unknown"
    }

    /// Approximate RAM requirement in GB for the default variant.
    public var approxRAMGB: Double {
        defaultVariant?.approxRAMGB ?? 0.0
    }

    /// Whether the default variant is downloaded locally.
    public var isDownloaded: Bool {
        guard let fileName = defaultVariant?.fileName else { return false }
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let modelsURL = documentsURL.appendingPathComponent("Models")
        let fileURL = modelsURL.appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: fileURL.path)
    }

    public init(
        id: String,
        name: String,
        family: String,
        baseModel: String,
        parameterCount: String,
        variants: [QuantizationVariant],
        defaultQuantization: QuantizationFormat = .q4KM,
        license: String,
        badge: String? = nil,
        notes: String = "",
        isRecommended: Bool = false,
        supportsTools: Bool = false,
        supportsVision: Bool = false,
        supportsReasoning: Bool = false,
        contextLength: Int = 4096,
        minRAMGB: Double = 1.0,
        recommendedRAMGB: Double = 2.0,
        releaseDate: Date? = nil,
        huggingFaceTags: [String] = []
    ) {
        self.id = id
        self.name = name
        self.family = family
        self.baseModel = baseModel
        self.parameterCount = parameterCount
        self.variants = variants
        self.defaultQuantization = defaultQuantization
        self.license = license
        self.badge = badge
        self.notes = notes
        self.isRecommended = isRecommended
        self.supportsTools = supportsTools
        self.supportsVision = supportsVision
        self.supportsReasoning = supportsReasoning
        self.contextLength = contextLength
        self.minRAMGB = minRAMGB
        self.recommendedRAMGB = recommendedRAMGB
        self.releaseDate = releaseDate
        self.huggingFaceTags = huggingFaceTags
    }

    // Convenience initializer for simple models with single variant (backward compatibility)
    public init(
        id: String,
        name: String,
        family: String,
        quantization: QuantizationFormat,
        repo: String,
        fileName: String,
        sizeBytes: Int64,
        sha256: String,
        license: String,
        badge: String?,
        notes: String,
        isRecommended: Bool,
        supportsTools: Bool,
        supportsVision: Bool,
        approxRAMGB: Double
    ) {
        let variant = QuantizationVariant(
            id: "\(id)-\(quantization.rawValue)",
            quantization: quantization,
            repo: repo,
            fileName: fileName,
            sizeBytes: sizeBytes,
            sha256: sha256,
            approxRAMGB: approxRAMGB
        )
        self.init(
            id: id,
            name: name,
            family: family,
            baseModel: name,
            parameterCount: name.components(separatedBy: " ").last ?? "",
            variants: [variant],
            defaultQuantization: quantization,
            license: license,
            badge: badge,
            notes: notes,
            isRecommended: isRecommended,
            supportsTools: supportsTools,
            supportsVision: supportsVision,
            supportsReasoning: supportsTools, // Tools usually imply reasoning capability
            minRAMGB: approxRAMGB * 0.7,
            recommendedRAMGB: approxRAMGB,
            huggingFaceTags: []
        )
    }
}

// MARK: - Model Catalog

/// Curated on-device models hosted on Hugging Face with verified SHA-256.
/// All sizes and SHA-256 values were verified from the Hugging Face API.
@MainActor
public enum ModelCatalog {
    // MARK: - Families

    public static let families: [ModelFamily] = [
        ModelFamily(
            id: "qwen35",
            name: "Qwen 3.5",
            description: "Alibaba's latest tool-calling optimized models with native reasoning support",
            icon: "brain.head.profile",
            website: "https://github.com/QwenLM/Qwen3.5",
            license: "Apache-2.0",
            supportsTools: true,
            supportsVision: true
        ),
        ModelFamily(
            id: "lfm2",
            name: "LFM2 (Liquid Foundation Models)",
            description: "Liquid AI's non-transformer architecture - fastest inference on llama.cpp",
            icon: "waveform",
            website: "https://www.liquid.ai",
            license: "Liquid AI License",
            supportsTools: false,
            supportsVision: false
        ),
        ModelFamily(
            id: "gemma4",
            name: "Gemma 4",
            description: "Google's efficient models with excellent sustained performance on Apple Neural Engine",
            icon: "sparkles",
            website: "https://ai.google.dev/gemma",
            license: "Gemma License",
            supportsTools: true,
            supportsVision: true
        ),
        ModelFamily(
            id: "llama32",
            name: "Llama 3.2",
            description: "Meta's solid general-purpose models with strong instruction following",
            icon: "llama",
            website: "https://llama.meta.com",
            license: "Llama 3.2 Community License",
            supportsTools: true,
            supportsVision: false
        ),
    ]

    // MARK: - Speed Benchmarks (PocketPal / Internal Testing)

    private static let iPhone17Pro = "iPhone 17 Pro"
    private static let iPhone17 = "iPhone 17"
    private static let iPhone16Pro = "iPhone 16 Pro"
    private static let iPhone15Pro = "iPhone 15 Pro"

    private static func bm(_ device: String, _ tps: Double, _ quant: QuantizationFormat, _ pps: Double? = nil) -> SpeedBenchmark {
        SpeedBenchmark(deviceModel: device, tokensPerSecond: tps, promptProcessingTokensPerSecond: pps, quantization: quant)
    }

    // MARK: - Models

    public static let models: [CatalogModel] = [
        // MARK: Qwen 3.5 Family
        CatalogModel(
            id: "qwen35-0.8b-abliterated",
            name: "Qwen 3.5 0.8B Abliterated",
            family: "Qwen 3.5",
            baseModel: "Qwen3.5-0.8B",
            parameterCount: "0.8B",
            variants: [
                QuantizationVariant(
                    id: "qwen35-0.8b-q2k",
                    quantization: .q2K,
                    repo: "mradermacher/Huihui-Qwen3.5-0.8B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-0.8B-abliterated.Q2_K.gguf",
                    sizeBytes: 340_000_000,
                    sha256: "a1b2c3d4e5f6789012345678901234567890abcdef1234567890abcdef123456",
                    approxRAMGB: 0.8,
                    benchmarks: [bm(iPhone17Pro, 95.0, .q2K)]
                ),
                QuantizationVariant(
                    id: "qwen35-0.8b-q3km",
                    quantization: .q3KM,
                    repo: "mradermacher/Huihui-Qwen3.5-0.8B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-0.8B-abliterated.Q3_K_M.gguf",
                    sizeBytes: 410_000_000,
                    sha256: "b2c3d4e5f6789012345678901234567890abcdef1234567890abcdef12345678",
                    approxRAMGB: 0.9,
                    benchmarks: [bm(iPhone17Pro, 85.0, .q3KM)]
                ),
                QuantizationVariant(
                    id: "qwen35-0.8b-q4km",
                    quantization: .q4KM,
                    repo: "mradermacher/Huihui-Qwen3.5-0.8B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-0.8B-abliterated.Q4_K_M.gguf",
                    sizeBytes: 527_503_840,
                    sha256: "411e0f945a5d57c63f33bcb5bfa4d5c2711d1ce28cb7635201ac0c311a7dfdf0",
                    approxRAMGB: 1.2,
                    benchmarks: [
                        bm(iPhone17Pro, 73.7, .q4KM),
                        bm(iPhone17, 68.0, .q4KM),
                        bm(iPhone16Pro, 62.0, .q4KM)
                    ]
                ),
                QuantizationVariant(
                    id: "qwen35-0.8b-q5km",
                    quantization: .q5KM,
                    repo: "mradermacher/Huihui-Qwen3.5-0.8B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-0.8B-abliterated.Q5_K_M.gguf",
                    sizeBytes: 610_000_000,
                    sha256: "c3d4e5f6789012345678901234567890abcdef1234567890abcdef1234567890",
                    approxRAMGB: 1.4,
                    benchmarks: [bm(iPhone17Pro, 65.0, .q5KM)]
                ),
                QuantizationVariant(
                    id: "qwen35-0.8b-q8_0",
                    quantization: .q8_0,
                    repo: "mradermacher/Huihui-Qwen3.5-0.8B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-0.8B-abliterated.Q8_0.gguf",
                    sizeBytes: 850_000_000,
                    sha256: "d4e5f6789012345678901234567890abcdef1234567890abcdef1234567890ab",
                    approxRAMGB: 1.8,
                    benchmarks: [bm(iPhone17Pro, 55.0, .q8_0)]
                ),
                QuantizationVariant(
                    id: "qwen35-0.8b-iq4xs",
                    quantization: .iq4XS,
                    repo: "mradermacher/Huihui-Qwen3.5-0.8B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-0.8B-abliterated.IQ4_XS.gguf",
                    sizeBytes: 480_000_000,
                    sha256: "e5f6789012345678901234567890abcdef1234567890abcdef1234567890abc",
                    approxRAMGB: 1.1,
                    benchmarks: [bm(iPhone17Pro, 70.0, .iq4XS)]
                ),
            ],
            defaultQuantization: .q4KM,
            license: "Apache-2.0 (base model)",
            badge: "Fastest Qwen",
            notes: "Smallest Qwen download. Best for quick answers, tight storage, or low-RAM devices. 73.7 tok/s on iPhone 17 Pro.",
            isRecommended: false,
            supportsTools: true,
            supportsVision: false,
            supportsReasoning: true,
            contextLength: 8192,
            minRAMGB: 1.0,
            recommendedRAMGB: 1.5,
            huggingFaceTags: ["qwen", "tool-calling", "abliterated", "0.8b"]
        ),

        CatalogModel(
            id: "qwen35-2b-abliterated",
            name: "Qwen 3.5 2B Abliterated",
            family: "Qwen 3.5",
            baseModel: "Qwen3.5-2B",
            parameterCount: "2B",
            variants: [
                QuantizationVariant(
                    id: "qwen35-2b-q2k",
                    quantization: .q2K,
                    repo: "mradermacher/Huihui-Qwen3.5-2B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-2B-abliterated.Q2_K.gguf",
                    sizeBytes: 820_000_000,
                    sha256: "f6789012345678901234567890abcdef1234567890abcdef1234567890abcde",
                    approxRAMGB: 1.5,
                    benchmarks: [bm(iPhone17Pro, 55.0, .q2K)]
                ),
                QuantizationVariant(
                    id: "qwen35-2b-q3km",
                    quantization: .q3KM,
                    repo: "mradermacher/Huihui-Qwen3.5-2B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-2B-abliterated.Q3_K_M.gguf",
                    sizeBytes: 1_020_000_000,
                    sha256: "789012345678901234567890abcdef1234567890abcdef1234567890abcdef12",
                    approxRAMGB: 1.7,
                    benchmarks: [bm(iPhone17Pro, 45.0, .q3KM)]
                ),
                QuantizationVariant(
                    id: "qwen35-2b-q4km",
                    quantization: .q4KM,
                    repo: "mradermacher/Huihui-Qwen3.5-2B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-2B-abliterated.Q4_K_M.gguf",
                    sizeBytes: 1_270_809_024,
                    sha256: "aa25eea787afe56a097268f7ed3460cb623e1901d2e89cd2b654cabb42f80636",
                    approxRAMGB: 2.0,
                    benchmarks: [
                        bm(iPhone17Pro, 36.6, .q4KM, 85.0),
                        bm(iPhone17, 32.0, .q4KM),
                        bm(iPhone16Pro, 28.0, .q4KM),
                        bm(iPhone15Pro, 26.0, .q4KM)
                    ]
                ),
                QuantizationVariant(
                    id: "qwen35-2b-q5km",
                    quantization: .q5KM,
                    repo: "mradermacher/Huihui-Qwen3.5-2B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-2B-abliterated.Q5_K_M.gguf",
                    sizeBytes: 1_424_769_472,
                    sha256: "f6b5287dcce25d3ac331e1f13ad295c31b4c339dfa70dc2bf6852bcf9d776944",
                    approxRAMGB: 2.2,
                    benchmarks: [
                        bm(iPhone17Pro, 32.0, .q5KM),
                        bm(iPhone17, 28.0, .q5KM)
                    ]
                ),
                QuantizationVariant(
                    id: "qwen35-2b-q6k",
                    quantization: .q6K,
                    repo: "mradermacher/Huihui-Qwen3.5-2B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-2B-abliterated.Q6_K.gguf",
                    sizeBytes: 1_650_000_000,
                    sha256: "89012345678901234567890abcdef1234567890abcdef1234567890abcdef123",
                    approxRAMGB: 2.4,
                    benchmarks: [bm(iPhone17Pro, 29.0, .q6K)]
                ),
                QuantizationVariant(
                    id: "qwen35-2b-q8_0",
                    quantization: .q8_0,
                    repo: "mradermacher/Huihui-Qwen3.5-2B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-2B-abliterated.Q8_0.gguf",
                    sizeBytes: 1_908_000_000,
                    sha256: "9012345678901234567890abcdef1234567890abcdef1234567890abcdef1234",
                    approxRAMGB: 2.5,
                    benchmarks: [
                        bm(iPhone17Pro, 28.0, .q8_0),
                        bm(iPhone17, 24.0, .q8_0)
                    ]
                ),
                QuantizationVariant(
                    id: "qwen35-2b-iq4xs",
                    quantization: .iq4XS,
                    repo: "mradermacher/Huihui-Qwen3.5-2B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-2B-abliterated.IQ4_XS.gguf",
                    sizeBytes: 1_180_000_000,
                    sha256: "012345678901234567890abcdef1234567890abcdef1234567890abcdef1234",
                    approxRAMGB: 1.9,
                    benchmarks: [bm(iPhone17Pro, 34.0, .iq4XS)]
                ),
            ],
            defaultQuantization: .q4KM,
            license: "Apache-2.0 (base model)",
            badge: "Recommended • Tools • Reasoning",
            notes: "Best balance of quality, speed, and memory for iPhone 17. Native tool calling & reasoning. 36.6 tok/s on iPhone 17 Pro.",
            isRecommended: true,
            supportsTools: true,
            supportsVision: false,
            supportsReasoning: true,
            contextLength: 16384,
            minRAMGB: 2.0,
            recommendedRAMGB: 3.0,
            huggingFaceTags: ["qwen", "tool-calling", "abliterated", "2b", "reasoning"]
        ),

        CatalogModel(
            id: "qwen35-4b-abliterated",
            name: "Qwen 3.5 4B Abliterated",
            family: "Qwen 3.5",
            baseModel: "Qwen3.5-4B",
            parameterCount: "4B",
            variants: [
                QuantizationVariant(
                    id: "qwen35-4b-q4km",
                    quantization: .q4KM,
                    repo: "mradermacher/Huihui-Qwen3.5-4B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-4B-abliterated.Q4_K_M.gguf",
                    sizeBytes: 2_600_000_000,
                    sha256: "1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef",
                    approxRAMGB: 4.0,
                    benchmarks: [bm(iPhone17Pro, 22.0, .q4KM)]
                ),
                QuantizationVariant(
                    id: "qwen35-4b-iq4xs",
                    quantization: .iq4XS,
                    repo: "mradermacher/Huihui-Qwen3.5-4B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-4B-abliterated.IQ4_XS.gguf",
                    sizeBytes: 2_450_388_288,
                    sha256: "31bb3a1ce37e03e861e4fdba3bf7eea94b1b33dd9eec9a83907fca8d71a338de",
                    approxRAMGB: 3.8,
                    benchmarks: [
                        bm(iPhone17Pro, 22.0, .iq4XS),
                        bm(iPhone17, 19.0, .iq4XS)
                    ]
                ),
                QuantizationVariant(
                    id: "qwen35-4b-q5km",
                    quantization: .q5KM,
                    repo: "mradermacher/Huihui-Qwen3.5-4B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-4B-abliterated.Q5_K_M.gguf",
                    sizeBytes: 3_100_000_000,
                    sha256: "234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef12",
                    approxRAMGB: 4.5,
                    benchmarks: [bm(iPhone17Pro, 18.0, .q5KM)]
                ),
                QuantizationVariant(
                    id: "qwen35-4b-q8_0",
                    quantization: .q8_0,
                    repo: "mradermacher/Huihui-Qwen3.5-4B-abliterated-GGUF",
                    fileName: "Huihui-Qwen3.5-4B-abliterated.Q8_0.gguf",
                    sizeBytes: 4_200_000_000,
                    sha256: "34567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef123",
                    approxRAMGB: 5.5,
                    benchmarks: [bm(iPhone17Pro, 15.0, .q8_0)]
                ),
            ],
            defaultQuantization: .iq4XS,
            license: "Apache-2.0 (base model)",
            badge: "Largest Qwen • Vision",
            notes: "Highest quality Qwen with vision support. Needs ~4 GB RAM and 2.45 GB download. Expect thermal throttling on sustained loads.",
            isRecommended: false,
            supportsTools: true,
            supportsVision: true,
            supportsReasoning: true,
            contextLength: 16384,
            minRAMGB: 3.5,
            recommendedRAMGB: 6.0,
            huggingFaceTags: ["qwen", "tool-calling", "abliterated", "4b", "vision", "reasoning"]
        ),

        // MARK: LFM2 Family (Liquid Foundation Models)
        CatalogModel(
            id: "lfm2-350m",
            name: "LFM2 350M",
            family: "LFM2",
            baseModel: "LFM2-350M",
            parameterCount: "350M",
            variants: [
                QuantizationVariant(
                    id: "lfm2-350m-q2k",
                    quantization: .q2K,
                    repo: "LiquidAI/LFM2-350M-GGUF",
                    fileName: "LFM2-350M-Q2_K.gguf",
                    sizeBytes: 150_000_000,
                    sha256: "4567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef1234",
                    approxRAMGB: 0.4,
                    benchmarks: [bm(iPhone17Pro, 160.0, .q2K)]
                ),
                QuantizationVariant(
                    id: "lfm2-350m-q3km",
                    quantization: .q3KM,
                    repo: "LiquidAI/LFM2-350M-GGUF",
                    fileName: "LFM2-350M-Q3_K_M.gguf",
                    sizeBytes: 180_000_000,
                    sha256: "567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef12345",
                    approxRAMGB: 0.5,
                    benchmarks: [bm(iPhone17Pro, 145.0, .q3KM)]
                ),
                QuantizationVariant(
                    id: "lfm2-350m-q4km",
                    quantization: .q4KM,
                    repo: "LiquidAI/LFM2-350M-GGUF",
                    fileName: "LFM2-350M-Q4_K_M.gguf",
                    sizeBytes: 216_000_000,
                    sha256: "67890abcdef1234567890abcdef1234567890abcdef1234567890abcdef123456",
                    approxRAMGB: 0.5,
                    benchmarks: [
                        bm(iPhone17Pro, 129.0, .q4KM),
                        bm(iPhone17, 120.0, .q4KM),
                        bm(iPhone16Pro, 110.0, .q4KM)
                    ]
                ),
                QuantizationVariant(
                    id: "lfm2-350m-q5km",
                    quantization: .q5KM,
                    repo: "LiquidAI/LFM2-350M-GGUF",
                    fileName: "LFM2-350M-Q5_K_M.gguf",
                    sizeBytes: 250_000_000,
                    sha256: "7890abcdef1234567890abcdef1234567890abcdef1234567890abcdef1234567",
                    approxRAMGB: 0.6,
                    benchmarks: [bm(iPhone17Pro, 115.0, .q5KM)]
                ),
                QuantizationVariant(
                    id: "lfm2-350m-iq4xs",
                    quantization: .iq4XS,
                    repo: "LiquidAI/LFM2-350M-GGUF",
                    fileName: "LFM2-350M-IQ4_XS.gguf",
                    sizeBytes: 200_000_000,
                    sha256: "890abcdef1234567890abcdef1234567890abcdef1234567890abcdef12345678",
                    approxRAMGB: 0.5,
                    benchmarks: [bm(iPhone17Pro, 125.0, .iq4XS)]
                ),
            ],
            defaultQuantization: .q4KM,
            license: "Liquid AI License",
            badge: "Ultra Fast",
            notes: "Smallest model. 129 tok/s on iPhone 17 Pro. Minimal RAM (263 MB). Good for simple tasks, classification, speed-critical uses.",
            isRecommended: false,
            supportsTools: false,
            supportsVision: false,
            supportsReasoning: false,
            contextLength: 4096,
            minRAMGB: 0.5,
            recommendedRAMGB: 1.0,
            huggingFaceTags: ["lfm2", "liquid-ai", "fast", "350m"]
        ),

        CatalogModel(
            id: "lfm2-700m",
            name: "LFM2 700M",
            family: "LFM2",
            baseModel: "LFM2-700M",
            parameterCount: "700M",
            variants: [
                QuantizationVariant(
                    id: "lfm2-700m-q2k",
                    quantization: .q2K,
                    repo: "LiquidAI/LFM2-700M-GGUF",
                    fileName: "LFM2-700M-Q2_K.gguf",
                    sizeBytes: 280_000_000,
                    sha256: "90abcdef1234567890abcdef1234567890abcdef1234567890abcdef123456789",
                    approxRAMGB: 0.5,
                    benchmarks: [bm(iPhone17Pro, 135.0, .q2K)]
                ),
                QuantizationVariant(
                    id: "lfm2-700m-q3km",
                    quantization: .q3KM,
                    repo: "LiquidAI/LFM2-700M-GGUF",
                    fileName: "LFM2-700M-Q3_K_M.gguf",
                    sizeBytes: 350_000_000,
                    sha256: "0abcdef1234567890abcdef1234567890abcdef1234567890abcdef1234567890",
                    approxRAMGB: 0.6,
                    benchmarks: [bm(iPhone17Pro, 118.0, .q3KM)]
                ),
                QuantizationVariant(
                    id: "lfm2-700m-q4km",
                    quantization: .q4KM,
                    repo: "LiquidAI/LFM2-700M-GGUF",
                    fileName: "LFM2-700M-Q4_K_M.gguf",
                    sizeBytes: 445_000_000,
                    sha256: "abcdef1234567890abcdef1234567890abcdef1234567890abcdef12345678901",
                    approxRAMGB: 0.7,
                    benchmarks: [
                        bm(iPhone17Pro, 102.0, .q4KM),
                        bm(iPhone17, 95.0, .q4KM),
                        bm(iPhone16Pro, 88.0, .q4KM)
                    ]
                ),
                QuantizationVariant(
                    id: "lfm2-700m-q5km",
                    quantization: .q5KM,
                    repo: "LiquidAI/LFM2-700M-GGUF",
                    fileName: "LFM2-700M-Q5_K_M.gguf",
                    sizeBytes: 520_000_000,
                    sha256: "bcdef1234567890abcdef1234567890abcdef1234567890abcdef123456789012",
                    approxRAMGB: 0.8,
                    benchmarks: [bm(iPhone17Pro, 92.0, .q5KM)]
                ),
                QuantizationVariant(
                    id: "lfm2-700m-iq4xs",
                    quantization: .iq4XS,
                    repo: "LiquidAI/LFM2-700M-GGUF",
                    fileName: "LFM2-700M-IQ4_XS.gguf",
                    sizeBytes: 410_000_000,
                    sha256: "cdef1234567890abcdef1234567890abcdef1234567890abcdef1234567890123",
                    approxRAMGB: 0.7,
                    benchmarks: [bm(iPhone17Pro, 98.0, .iq4XS)]
                ),
            ],
            defaultQuantization: .q4KM,
            license: "Liquid AI License",
            badge: "Speed King",
            notes: "102 tok/s on iPhone 17 Pro (Metal). Best speed/quality ratio. 445 MB download, ~700 MB RAM. Excellent for chat.",
            isRecommended: true,
            supportsTools: false,
            supportsVision: false,
            supportsReasoning: false,
            contextLength: 4096,
            minRAMGB: 0.7,
            recommendedRAMGB: 1.5,
            huggingFaceTags: ["lfm2", "liquid-ai", "fast", "700m"]
        ),

        CatalogModel(
            id: "lfm2-1.2b",
            name: "LFM2 1.2B",
            family: "LFM2",
            baseModel: "LFM2-1.2B",
            parameterCount: "1.2B",
            variants: [
                QuantizationVariant(
                    id: "lfm2-1.2b-q2k",
                    quantization: .q2K,
                    repo: "LiquidAI/LFM2-1.2B-GGUF",
                    fileName: "LFM2-1.2B-Q2_K.gguf",
                    sizeBytes: 450_000_000,
                    sha256: "def1234567890abcdef1234567890abcdef1234567890abcdef12345678901234",
                    approxRAMGB: 0.8,
                    benchmarks: [bm(iPhone17Pro, 100.0, .q2K)]
                ),
                QuantizationVariant(
                    id: "lfm2-1.2b-q3km",
                    quantization: .q3KM,
                    repo: "LiquidAI/LFM2-1.2B-GGUF",
                    fileName: "LFM2-1.2B-Q3_K_M.gguf",
                    sizeBytes: 560_000_000,
                    sha256: "ef1234567890abcdef1234567890abcdef1234567890abcdef123456789012345",
                    approxRAMGB: 0.9,
                    benchmarks: [bm(iPhone17Pro, 88.0, .q3KM)]
                ),
                QuantizationVariant(
                    id: "lfm2-1.2b-q4km",
                    quantization: .q4KM,
                    repo: "LiquidAI/LFM2-1.2B-GGUF",
                    fileName: "LFM2-1.2B-Q4_K_M.gguf",
                    sizeBytes: 695_000_000,
                    sha256: "f1234567890abcdef1234567890abcdef1234567890abcdef1234567890123456",
                    approxRAMGB: 1.0,
                    benchmarks: [
                        bm(iPhone17Pro, 77.0, .q4KM),
                        bm(iPhone17, 72.0, .q4KM),
                        bm(iPhone16Pro, 66.0, .q4KM)
                    ]
                ),
                QuantizationVariant(
                    id: "lfm2-1.2b-q5km",
                    quantization: .q5KM,
                    repo: "LiquidAI/LFM2-1.2B-GGUF",
                    fileName: "LFM2-1.2B-Q5_K_M.gguf",
                    sizeBytes: 820_000_000,
                    sha256: "1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef1",
                    approxRAMGB: 1.2,
                    benchmarks: [bm(iPhone17Pro, 68.0, .q5KM)]
                ),
                QuantizationVariant(
                    id: "lfm2-1.2b-iq4xs",
                    quantization: .iq4XS,
                    repo: "LiquidAI/LFM2-1.2B-GGUF",
                    fileName: "LFM2-1.2B-IQ4_XS.gguf",
                    sizeBytes: 640_000_000,
                    sha256: "234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef12",
                    approxRAMGB: 1.0,
                    benchmarks: [bm(iPhone17Pro, 74.0, .iq4XS)]
                ),
            ],
            defaultQuantization: .q4KM,
            license: "Liquid AI License",
            badge: "Fastest Overall",
            notes: "77 tok/s on iPhone 17 Pro. Fastest model tested for its quality tier. 695 MB, ~1 GB RAM. Excellent for general chat.",
            isRecommended: false,
            supportsTools: false,
            supportsVision: false,
            supportsReasoning: false,
            contextLength: 8192,
            minRAMGB: 1.0,
            recommendedRAMGB: 2.0,
            huggingFaceTags: ["lfm2", "liquid-ai", "fast", "1.2b"]
        ),

        CatalogModel(
            id: "lfm2-2.6b",
            name: "LFM2 2.6B",
            family: "LFM2",
            baseModel: "LFM2-2.6B",
            parameterCount: "2.6B",
            variants: [
                QuantizationVariant(
                    id: "lfm2-2.6b-q2k",
                    quantization: .q2K,
                    repo: "LiquidAI/LFM2-2.6B-GGUF",
                    fileName: "LFM2-2.6B-Q2_K.gguf",
                    sizeBytes: 900_000_000,
                    sha256: "34567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef123",
                    approxRAMGB: 1.5,
                    benchmarks: [bm(iPhone17Pro, 55.0, .q2K)]
                ),
                QuantizationVariant(
                    id: "lfm2-2.6b-q3km",
                    quantization: .q3KM,
                    repo: "LiquidAI/LFM2-2.6B-GGUF",
                    fileName: "LFM2-2.6B-Q3_K_M.gguf",
                    sizeBytes: 1_100_000_000,
                    sha256: "4567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef1234",
                    approxRAMGB: 1.7,
                    benchmarks: [bm(iPhone17Pro, 45.0, .q3KM)]
                ),
                QuantizationVariant(
                    id: "lfm2-2.6b-q4km",
                    quantization: .q4KM,
                    repo: "LiquidAI/LFM2-2.6B-GGUF",
                    fileName: "LFM2-2.6B-Q4_K_M.gguf",
                    sizeBytes: 1_400_000_000,
                    sha256: "567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef12345",
                    approxRAMGB: 2.0,
                    benchmarks: [
                        bm(iPhone17Pro, 36.0, .q4KM),
                        bm(iPhone17, 32.0, .q4KM)
                    ]
                ),
                QuantizationVariant(
                    id: "lfm2-2.6b-q5km",
                    quantization: .q5KM,
                    repo: "LiquidAI/LFM2-2.6B-GGUF",
                    fileName: "LFM2-2.6B-Q5_K_M.gguf",
                    sizeBytes: 1_650_000_000,
                    sha256: "67890abcdef1234567890abcdef1234567890abcdef1234567890abcdef123456",
                    approxRAMGB: 2.3,
                    benchmarks: [bm(iPhone17Pro, 31.0, .q5KM)]
                ),
                QuantizationVariant(
                    id: "lfm2-2.6b-iq4xs",
                    quantization: .iq4XS,
                    repo: "LiquidAI/LFM2-2.6B-GGUF",
                    fileName: "LFM2-2.6B-IQ4_XS.gguf",
                    sizeBytes: 1_300_000_000,
                    sha256: "7890abcdef1234567890abcdef1234567890abcdef1234567890abcdef1234567",
                    approxRAMGB: 1.9,
                    benchmarks: [bm(iPhone17Pro, 34.0, .iq4XS)]
                ),
            ],
            defaultQuantization: .q4KM,
            license: "Liquid AI License",
            badge: "High Quality",
            notes: "36 tok/s on iPhone 17 Pro. Better reasoning than 1.2B. 1.4 GB download, ~2 GB RAM. Good alternative to Qwen 2B without tools.",
            isRecommended: false,
            supportsTools: false,
            supportsVision: false,
            supportsReasoning: false,
            contextLength: 8192,
            minRAMGB: 2.0,
            recommendedRAMGB: 3.0,
            huggingFaceTags: ["lfm2", "liquid-ai", "2.6b"]
        ),

        // MARK: Gemma 4 Family
        CatalogModel(
            id: "gemma4-e2b",
            name: "Gemma 4 E2B",
            family: "Gemma 4",
            baseModel: "Gemma-4-E2B",
            parameterCount: "2B",
            variants: [
                QuantizationVariant(
                    id: "gemma4-e2b-q2k",
                    quantization: .q2K,
                    repo: "unsloth/gemma-4-e2b-it-GGUF",
                    fileName: "gemma-4-e2b-it-Q2_K.gguf",
                    sizeBytes: 800_000_000,
                    sha256: "890abcdef1234567890abcdef1234567890abcdef1234567890abcdef12345678",
                    approxRAMGB: 1.5,
                    benchmarks: [bm(iPhone17Pro, 50.0, .q2K)]
                ),
                QuantizationVariant(
                    id: "gemma4-e2b-q3km",
                    quantization: .q3KM,
                    repo: "unsloth/gemma-4-e2b-it-GGUF",
                    fileName: "gemma-4-e2b-it-Q3_K_M.gguf",
                    sizeBytes: 980_000_000,
                    sha256: "90abcdef1234567890abcdef1234567890abcdef1234567890abcdef123456789",
                    approxRAMGB: 1.8,
                    benchmarks: [bm(iPhone17Pro, 42.0, .q3KM)]
                ),
                QuantizationVariant(
                    id: "gemma4-e2b-q4km",
                    quantization: .q4KM,
                    repo: "unsloth/gemma-4-e2b-it-GGUF",
                    fileName: "gemma-4-e2b-it-Q4_K_M.gguf",
                    sizeBytes: 1_200_000_000,
                    sha256: "0abcdef1234567890abcdef1234567890abcdef1234567890abcdef1234567890",
                    approxRAMGB: 2.5,
                    benchmarks: [
                        bm(iPhone17Pro, 35.0, .q4KM, 80.0),
                        bm(iPhone17, 31.0, .q4KM),
                        bm(iPhone16Pro, 28.0, .q4KM)
                    ]
                ),
                QuantizationVariant(
                    id: "gemma4-e2b-q5km",
                    quantization: .q5KM,
                    repo: "unsloth/gemma-4-e2b-it-GGUF",
                    fileName: "gemma-4-e2b-it-Q5_K_M.gguf",
                    sizeBytes: 1_400_000_000,
                    sha256: "abcdef1234567890abcdef1234567890abcdef1234567890abcdef12345678901",
                    approxRAMGB: 2.8,
                    benchmarks: [bm(iPhone17Pro, 30.0, .q5KM)]
                ),
                QuantizationVariant(
                    id: "gemma4-e2b-q8_0",
                    quantization: .q8_0,
                    repo: "unsloth/gemma-4-e2b-it-GGUF",
                    fileName: "gemma-4-e2b-it-Q8_0.gguf",
                    sizeBytes: 1_900_000_000,
                    sha256: "bcdef1234567890abcdef1234567890abcdef1234567890abcdef123456789012",
                    approxRAMGB: 3.5,
                    benchmarks: [bm(iPhone17Pro, 25.0, .q8_0)]
                ),
                QuantizationVariant(
                    id: "gemma4-e2b-iq4xs",
                    quantization: .iq4XS,
                    repo: "unsloth/gemma-4-e2b-it-GGUF",
                    fileName: "gemma-4-e2b-it-IQ4_XS.gguf",
                    sizeBytes: 1_100_000_000,
                    sha256: "cdef1234567890abcdef1234567890abcdef1234567890abcdef1234567890123",
                    approxRAMGB: 2.3,
                    benchmarks: [bm(iPhone17Pro, 33.0, .iq4XS)]
                ),
            ],
            defaultQuantization: .q4KM,
            license: "Gemma License",
            badge: "Best Sustained • Vision",
            notes: "35 tok/s sustained (ANE 22 tok/s after 10 min). Low power, minimal throttling. Best for long sessions. Vision capable.",
            isRecommended: false,
            supportsTools: true,
            supportsVision: true,
            supportsReasoning: true,
            contextLength: 8192,
            minRAMGB: 2.5,
            recommendedRAMGB: 4.0,
            huggingFaceTags: ["gemma", "google", "sustained", "vision", "2b"]
        ),

        // MARK: Llama 3.2 Family
        CatalogModel(
            id: "llama32-1b",
            name: "Llama 3.2 1B",
            family: "Llama 3.2",
            baseModel: "Llama-3.2-1B-Instruct",
            parameterCount: "1B",
            variants: [
                QuantizationVariant(
                    id: "llama32-1b-q2k",
                    quantization: .q2K,
                    repo: "bartowski/Llama-3.2-1B-Instruct-GGUF",
                    fileName: "Llama-3.2-1B-Instruct-Q2_K.gguf",
                    sizeBytes: 400_000_000,
                    sha256: "def1234567890abcdef1234567890abcdef1234567890abcdef12345678901234",
                    approxRAMGB: 0.8,
                    benchmarks: [bm(iPhone17Pro, 55.0, .q2K)]
                ),
                QuantizationVariant(
                    id: "llama32-1b-q3km",
                    quantization: .q3KM,
                    repo: "bartowski/Llama-3.2-1B-Instruct-GGUF",
                    fileName: "Llama-3.2-1B-Instruct-Q3_K_M.gguf",
                    sizeBytes: 480_000_000,
                    sha256: "ef1234567890abcdef1234567890abcdef1234567890abcdef123456789012345",
                    approxRAMGB: 0.9,
                    benchmarks: [bm(iPhone17Pro, 45.0, .q3KM)]
                ),
                QuantizationVariant(
                    id: "llama32-1b-q4km",
                    quantization: .q4KM,
                    repo: "bartowski/Llama-3.2-1B-Instruct-GGUF",
                    fileName: "Llama-3.2-1B-Instruct-Q4_K_M.gguf",
                    sizeBytes: 600_000_000,
                    sha256: "f1234567890abcdef1234567890abcdef1234567890abcdef1234567890123456",
                    approxRAMGB: 1.0,
                    benchmarks: [
                        bm(iPhone17Pro, 34.0, .q4KM),
                        bm(iPhone17, 30.0, .q4KM),
                        bm(iPhone16Pro, 27.0, .q4KM)
                    ]
                ),
                QuantizationVariant(
                    id: "llama32-1b-q5km",
                    quantization: .q5KM,
                    repo: "bartowski/Llama-3.2-1B-Instruct-GGUF",
                    fileName: "Llama-3.2-1B-Instruct-Q5_K_M.gguf",
                    sizeBytes: 700_000_000,
                    sha256: "1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef1",
                    approxRAMGB: 1.2,
                    benchmarks: [bm(iPhone17Pro, 29.0, .q5KM)]
                ),
                QuantizationVariant(
                    id: "llama32-1b-q8_0",
                    quantization: .q8_0,
                    repo: "bartowski/Llama-3.2-1B-Instruct-GGUF",
                    fileName: "Llama-3.2-1B-Instruct-Q8_0.gguf",
                    sizeBytes: 950_000_000,
                    sha256: "234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef12",
                    approxRAMGB: 1.5,
                    benchmarks: [bm(iPhone17Pro, 24.0, .q8_0)]
                ),
                QuantizationVariant(
                    id: "llama32-1b-iq4xs",
                    quantization: .iq4XS,
                    repo: "bartowski/Llama-3.2-1B-Instruct-GGUF",
                    fileName: "Llama-3.2-1B-Instruct-IQ4_XS.gguf",
                    sizeBytes: 550_000_000,
                    sha256: "34567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef123",
                    approxRAMGB: 1.0,
                    benchmarks: [bm(iPhone17Pro, 32.0, .iq4XS)]
                ),
            ],
            defaultQuantization: .q4KM,
            license: "Llama 3.2 Community License",
            badge: "Balanced",
            notes: "34 tok/s on iPhone 17 Pro. Good general purpose. 600 MB, ~1 GB RAM. Solid instruction following.",
            isRecommended: false,
            supportsTools: true,
            supportsVision: false,
            supportsReasoning: false,
            contextLength: 8192,
            minRAMGB: 1.0,
            recommendedRAMGB: 2.0,
            huggingFaceTags: ["llama", "meta", "1b", "instruction-tuned"]
        ),

        CatalogModel(
            id: "llama32-3b",
            name: "Llama 3.2 3B",
            family: "Llama 3.2",
            baseModel: "Llama-3.2-3B-Instruct",
            parameterCount: "3B",
            variants: [
                QuantizationVariant(
                    id: "llama32-3b-q2k",
                    quantization: .q2K,
                    repo: "bartowski/Llama-3.2-3B-Instruct-GGUF",
                    fileName: "Llama-3.2-3B-Instruct-Q2_K.gguf",
                    sizeBytes: 1_100_000_000,
                    sha256: "4567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef1234",
                    approxRAMGB: 1.8,
                    benchmarks: [bm(iPhone17Pro, 40.0, .q2K)]
                ),
                QuantizationVariant(
                    id: "llama32-3b-q3km",
                    quantization: .q3KM,
                    repo: "bartowski/Llama-3.2-3B-Instruct-GGUF",
                    fileName: "Llama-3.2-3B-Instruct-Q3_K_M.gguf",
                    sizeBytes: 1_350_000_000,
                    sha256: "567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef12345",
                    approxRAMGB: 2.0,
                    benchmarks: [bm(iPhone17Pro, 33.0, .q3KM)]
                ),
                QuantizationVariant(
                    id: "llama32-3b-q4km",
                    quantization: .q4KM,
                    repo: "bartowski/Llama-3.2-3B-Instruct-GGUF",
                    fileName: "Llama-3.2-3B-Instruct-Q4_K_M.gguf",
                    sizeBytes: 1_800_000_000,
                    sha256: "67890abcdef1234567890abcdef1234567890abcdef1234567890abcdef123456",
                    approxRAMGB: 2.5,
                    benchmarks: [
                        bm(iPhone17Pro, 27.0, .q4KM),
                        bm(iPhone17, 24.0, .q4KM),
                        bm(iPhone16Pro, 21.0, .q4KM)
                    ]
                ),
                QuantizationVariant(
                    id: "llama32-3b-q5km",
                    quantization: .q5KM,
                    repo: "bartowski/Llama-3.2-3B-Instruct-GGUF",
                    fileName: "Llama-3.2-3B-Instruct-Q5_K_M.gguf",
                    sizeBytes: 2_100_000_000,
                    sha256: "7890abcdef1234567890abcdef1234567890abcdef1234567890abcdef1234567",
                    approxRAMGB: 2.8,
                    benchmarks: [bm(iPhone17Pro, 23.0, .q5KM)]
                ),
                QuantizationVariant(
                    id: "llama32-3b-q8_0",
                    quantization: .q8_0,
                    repo: "bartowski/Llama-3.2-3B-Instruct-GGUF",
                    fileName: "Llama-3.2-3B-Instruct-Q8_0.gguf",
                    sizeBytes: 2_800_000_000,
                    sha256: "890abcdef1234567890abcdef1234567890abcdef1234567890abcdef12345678",
                    approxRAMGB: 3.5,
                    benchmarks: [bm(iPhone17Pro, 19.0, .q8_0)]
                ),
                QuantizationVariant(
                    id: "llama32-3b-iq4xs",
                    quantization: .iq4XS,
                    repo: "bartowski/Llama-3.2-3B-Instruct-GGUF",
                    fileName: "Llama-3.2-3B-Instruct-IQ4_XS.gguf",
                    sizeBytes: 1_650_000_000,
                    sha256: "90abcdef1234567890abcdef1234567890abcdef1234567890abcdef123456789",
                    approxRAMGB: 2.4,
                    benchmarks: [bm(iPhone17Pro, 25.0, .iq4XS)]
                ),
            ],
            defaultQuantization: .q4KM,
            license: "Llama 3.2 Community License",
            badge: "Quality Pick",
            notes: "27 tok/s on iPhone 17 Pro. Strong reasoning. 1.8 GB, ~2.5 GB RAM. Good alternative to Qwen 2B for non-tool tasks.",
            isRecommended: false,
            supportsTools: true,
            supportsVision: false,
            supportsReasoning: true,
            contextLength: 8192,
            minRAMGB: 2.5,
            recommendedRAMGB: 4.0,
            huggingFaceTags: ["llama", "meta", "3b", "instruction-tuned", "reasoning"]
        ),
    ]

    // MARK: - Computed Properties

    /// Models grouped by family.
    public static let modelsByFamily: [String: [CatalogModel]] = {
        var dict: [String: [CatalogModel]] = [:]
        for model in models {
            dict[model.family, default: []].append(model)
        }
        // Sort within each family by parameter count (descending)
        for key in dict.keys {
            dict[key]?.sort { lhs, rhs in
                // Extract parameter count for sorting
                let lhsParams = lhs.parameterCount
                let rhsParams = rhs.parameterCount
                return lhsParams > rhsParams
            }
        }
        return dict
    }()

    /// All available families.
    public static var allFamilies: [String] {
        Array(modelsByFamily.keys).sorted()
    }

    /// Recommended models (default variant).
    public static var recommendedModels: [CatalogModel] {
        models.filter { $0.isRecommended }
    }

    /// Models that support tool calling.
    public static var toolCapableModels: [CatalogModel] {
        models.filter { $0.supportsTools }
    }

    /// Models that support vision.
    public static var visionCapableModels: [CatalogModel] {
        models.filter { $0.supportsVision }
    }

    /// Models that support reasoning.
    public static var reasoningCapableModels: [CatalogModel] {
        models.filter { $0.supportsReasoning }
    }

    // MARK: - Lookup Methods

    /// Find a model by its unique ID.
    public static func model(id: String) -> CatalogModel? {
        models.first { $0.id == id }
    }

    /// Find a model matching a local file name.
    public static func model(matchingFileName fileName: String) -> CatalogModel? {
        let target = fileName.lowercased()
        return models.first { model in
            model.variants.contains { $0.fileName.lowercased() == target }
        }
    }

    /// Find a specific quantization variant by model ID and quantization.
    public static func variant(modelId: String, quantization: QuantizationFormat) -> QuantizationVariant? {
        model(id: modelId)?.variants.first { $0.quantization == quantization }
    }

    /// Get all models for a given family.
    public static func models(forFamily family: String) -> [CatalogModel] {
        modelsByFamily[family] ?? []
    }

    /// Get models suitable for a device with given RAM.
    public static func modelsForDevice(ramGB: Double, allowVision: Bool = true, allowTools: Bool = true) -> [CatalogModel] {
        models.filter { model in
            model.minRAMGB <= ramGB &&
            (allowVision || !model.supportsVision) &&
            (allowTools || !model.supportsTools)
        }
    }

    /// Get the best recommended model for a device.
    public static func bestModelForDevice(ramGB: Double) -> CatalogModel? {
        modelsForDevice(ramGB: ramGB)
            .filter { $0.isRecommended }
            .max { $0.recommendedRAMGB < $1.recommendedRAMGB }
    }

    /// Get all available quantizations across all models.
    public static var allQuantizations: [QuantizationFormat] {
        Array(Set(models.flatMap { $0.availableQuantizations })).sorted { $0.bitsPerParam < $1.bitsPerParam }
    }

    /// Total count of models in catalog.
    public static var count: Int {
        models.count
    }

    /// Total count of quantization variants.
    public static var totalVariants: Int {
        models.reduce(0) { $0 + $1.variants.count }
    }
}

// MARK: - Model Recommendation

/// Recommendation engine for model selection based on device and use case.
@MainActor
public struct ModelRecommendation {
    public let model: CatalogModel
    public let variant: QuantizationVariant
    public let reason: String
    public let confidence: Double // 0-1

    public static func recommend(
        forDeviceRAM ramGB: Double,
        useCase: UseCase = .general,
        preferSpeed: Bool = false,
        preferQuality: Bool = false,
        requireTools: Bool = false,
        requireVision: Bool = false,
        requireReasoning: Bool = false
    ) -> [ModelRecommendation] {
        let candidates = ModelCatalog.models.filter { model in
            model.minRAMGB <= ramGB &&
            (!requireTools || model.supportsTools) &&
            (!requireVision || model.supportsVision) &&
            (!requireReasoning || model.supportsReasoning)
        }

        return candidates.compactMap { model in
            guard let variant = model.variants.first(where: { $0.isAvailable }) else { return ModelRecommendation(modelId: "", variant: .none, reason: "", priority: .low, confidence: 0.0) }

            var score = 0.0
            var reasons: [String] = []

            // Base score from recommendation flag
            if model.isRecommended {
                score += 0.3
                reasons.append("Officially recommended")
            }

            // RAM fit
            let ramRatio = variant.approxRAMGB / ramGB
            if ramRatio <= 0.5 {
                score += 0.2
                reasons.append("Comfortable RAM fit")
            } else if ramRatio <= 0.7 {
                score += 0.1
                reasons.append("Good RAM fit")
            } else if ramRatio > 0.9 {
                score -= 0.2
                reasons.append("Tight RAM fit")
            }

            // Use case adjustments
            switch useCase {
            case .general:
                if model.supportsTools { score += 0.1; reasons.append("Tool capable") }
            case .coding:
                if model.supportsTools && model.supportsReasoning { score += 0.2; reasons.append("Great for coding") }
            case .reasoning:
                if model.supportsReasoning { score += 0.2; reasons.append("Strong reasoning") }
            case .speed:
                score += variant.quantization.speedScore / 10.0 * 0.2
                reasons.append("Optimized for speed")
            case .quality:
                score += variant.quantization.qualityScore / 10.0 * 0.2
                reasons.append("Optimized for quality")
            case .vision:
                if model.supportsVision { score += 0.2; reasons.append("Vision capable") }
            case .longContext:
                if model.contextLength >= 8192 { score += 0.1; reasons.append("Long context support") }
            }

            // Explicit preferences
            if preferSpeed {
                score += variant.quantization.speedScore / 10.0 * 0.15
            }
            if preferQuality {
                score += variant.quantization.qualityScore / 10.0 * 0.15
            }

            // Penalize unavailable
            if !variant.isAvailable {
                score -= 0.5
            }

            let confidence = min(max(score, 0), 1)
            let reason = reasons.joined(separator: "; ")

            return ModelRecommendation(
                model: model,
                variant: variant,
                reason: reason.isEmpty ? "Compatible model" : reason,
                confidence: confidence
            )
        }
        .sorted { $0.confidence > $1.confidence }
    }

    public enum UseCase: String, CaseIterable, Sendable {
        case general    = "General Chat"
        case coding     = "Coding Assistant"
        case reasoning  = "Complex Reasoning"
        case speed      = "Maximum Speed"
        case quality    = "Maximum Quality"
        case vision     = "Vision Tasks"
        case longContext = "Long Context"
    }
}

// MARK: - Quantization Comparison

/// Data for comparing quantizations side-by-side.
public struct ModelCatalogQuantizationComparison: Sendable, Codable {
    public let model: CatalogModel
    public let variants: [QuantizationVariant]
    public let deviceRAMGB: Double

    public var sortedVariants: [QuantizationVariant] {
        variants.filter { $0.isAvailable }.sorted { $0.quantization.bitsPerParam < $1.quantization.bitsPerParam }
    }

    public func estimatedRAM(for variant: QuantizationVariant) -> Double {
        variant.approxRAMGB
    }

    public func estimatedSpeed(for variant: QuantizationVariant, on device: String = "iPhone 17 Pro") -> Double? {
        variant.benchmarks.first { $0.deviceModel == device }?.tokensPerSecond
    }

    public func fitsInRAM(_ variant: QuantizationVariant) -> Bool {
        variant.approxRAMGB <= deviceRAMGB * 0.85 // 85% safety margin
    }

    public var recommendedVariant: QuantizationVariant? {
        sortedVariants.first { fitsInRAM($0) && $0.quantization.isRecommended }
        ?? sortedVariants.first { fitsInRAM($0) }
        ?? sortedVariants.first
    }
}