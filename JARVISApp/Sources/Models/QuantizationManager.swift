import Foundation

// MARK: - Quantization Format (Extended)

// Note: QuantizationFormat is defined in ModelCatalog.swift
// This file extends it with quantization-specific management logic

// MARK: - Quantization Info

/// Detailed information about a quantization format.
public struct QuantizationInfo: Sendable, Codable, Hashable {
    public let format: QuantizationFormat
    public let name: String
    public let description: String
    public let bitsPerParameter: Double
    public let sizeReductionVsFP16: Double // Percentage
    public let qualityScore: Int // 1-10
    public let speedScore: Int // 1-10
    public let perplexityIncrease: Double // Estimated % increase vs FP16
    public let recommendedUseCases: [String]
    public let notRecommendedFor: [String]
    public let minRAMGB: Double // Minimum RAM for viable use
    public let llamaCppSupport: String // Version when support was added

    public static let all: [QuantizationInfo] = [
        QuantizationInfo(
            format: .q2K,
            name: "Q2_K",
            description: "Smallest quantization, 2-bit with K-means clustering. Significant quality loss but minimal size.",
            bitsPerParameter: 2.5,
            sizeReductionVsFP16: 84.4,
            qualityScore: 3,
            speedScore: 10,
            perplexityIncrease: 15.0,
            recommendedUseCases: ["Extremely constrained devices", "Testing only", "Classification tasks"],
            notRecommendedFor: ["Chat", "Reasoning", "Coding", "Production use"],
            minRAMGB: 0.5,
            llamaCppSupport: "b2560+"
        ),
        QuantizationInfo(
            format: .q3KM,
            name: "Q3_K_M",
            description: "3-bit K-means medium. Better than Q2_K but still significant quality loss.",
            bitsPerParameter: 3.4,
            sizeReductionVsFP16: 78.1,
            qualityScore: 5,
            speedScore: 9,
            perplexityIncrease: 8.0,
            recommendedUseCases: ["Very low RAM devices", "Simple tasks", "Speed-critical applications"],
            notRecommendedFor: ["Complex reasoning", "Coding", "Long conversations"],
            minRAMGB: 0.7,
            llamaCppSupport: "b2560+"
        ),
        QuantizationInfo(
            format: .q4KM,
            name: "Q4_K_M (Recommended)",
            description: "4-bit K-means medium. Best balance of quality, speed, and size. Default recommendation for most use cases.",
            bitsPerParameter: 4.5,
            sizeReductionVsFP16: 71.9,
            qualityScore: 7,
            speedScore: 8,
            perplexityIncrease: 2.5,
            recommendedUseCases: ["General chat", "Coding assistance", "Reasoning tasks", "Most use cases"],
            notRecommendedFor: ["Maximum quality requirements"],
            minRAMGB: 1.0,
            llamaCppSupport: "b2560+"
        ),
        QuantizationInfo(
            format: .q5KM,
            name: "Q5_K_M",
            description: "5-bit K-means medium. Higher quality than Q4_K_M with moderate size increase.",
            bitsPerParameter: 5.5,
            sizeReductionVsFP16: 65.6,
            qualityScore: 8,
            speedScore: 7,
            perplexityIncrease: 1.2,
            recommendedUseCases: ["Quality-critical tasks", "Complex reasoning", "When RAM allows"],
            notRecommendedFor: ["Speed-critical applications", "Low RAM devices"],
            minRAMGB: 1.5,
            llamaCppSupport: "b2560+"
        ),
        QuantizationInfo(
            format: .q6K,
            name: "Q6_K",
            description: "6-bit K-means. High quality, approaching Q8_0 with smaller size.",
            bitsPerParameter: 6.5,
            sizeReductionVsFP16: 59.4,
            qualityScore: 9,
            speedScore: 6,
            perplexityIncrease: 0.6,
            recommendedUseCases: ["High quality needs", "Near-FP16 quality desired"],
            notRecommendedFor: ["Low RAM", "Maximum speed"],
            minRAMGB: 2.0,
            llamaCppSupport: "b2560+"
        ),
        QuantizationInfo(
            format: .q8_0,
            name: "Q8_0",
            description: "8-bit quantization. Near-FP16 quality with 50% size reduction.",
            bitsPerParameter: 8.5,
            sizeReductionVsFP16: 46.9,
            qualityScore: 10,
            speedScore: 5,
            perplexityIncrease: 0.1,
            recommendedUseCases: ["Maximum quality", "Critical reasoning", "Benchmarking"],
            notRecommendedFor: ["Speed-critical", "Low RAM devices", "Battery-sensitive use"],
            minRAMGB: 2.5,
            llamaCppSupport: "b2560+"
        ),
        QuantizationInfo(
            format: .iq4XS,
            name: "IQ4_XS (Importance Quantization)",
            description: "4-bit importance quantization. Better quality than Q4_K_M at similar size. Uses importance matrix.",
            bitsPerParameter: 4.25,
            sizeReductionVsFP16: 73.4,
            qualityScore: 8,
            speedScore: 8,
            perplexityIncrease: 1.8,
            recommendedUseCases: ["Quality-conscious users", "Alternative to Q4_K_M", "When available"],
            notRecommendedFor: ["Maximum speed needs"],
            minRAMGB: 1.0,
            llamaCppSupport: "b4000+"
        ),
        QuantizationInfo(
            format: .iq4NL,
            name: "IQ4_NL",
            description: "4-bit importance quantization (non-linear). Slightly better quality than IQ4_XS.",
            bitsPerParameter: 4.5,
            sizeReductionVsFP16: 71.9,
            qualityScore: 8,
            speedScore: 7,
            perplexityIncrease: 1.5,
            recommendedUseCases: ["Quality over speed", "When IQ4_XS not available"],
            notRecommendedFor: ["Speed-critical"],
            minRAMGB: 1.0,
            llamaCppSupport: "b4000+"
        ),
        QuantizationInfo(
            format: .iq3XXS,
            name: "IQ3_XXS",
            description: "3-bit importance quantization (extra extra small). Smallest importance quantization.",
            bitsPerParameter: 3.0,
            sizeReductionVsFP16: 81.3,
            qualityScore: 4,
            speedScore: 9,
            perplexityIncrease: 10.0,
            recommendedUseCases: ["Ultra-constrained devices", "When Q3_K_M not available"],
            notRecommendedFor: ["General use", "Reasoning", "Chat"],
            minRAMGB: 0.5,
            llamaCppSupport: "b4000+"
        ),
        QuantizationInfo(
            format: .f16,
            name: "FP16 (Half Precision)",
            description: "Full 16-bit floating point. Baseline quality, largest size.",
            bitsPerParameter: 16,
            sizeReductionVsFP16: 0,
            qualityScore: 10,
            speedScore: 3,
            perplexityIncrease: 0,
            recommendedUseCases: ["Reference quality", "Research", "When quantization unacceptable"],
            notRecommendedFor: ["Mobile devices", "Production apps", "Limited storage"],
            minRAMGB: 4.0,
            llamaCppSupport: "Always"
        ),
        QuantizationInfo(
            format: .f32,
            name: "FP32 (Full Precision)",
            description: "Full 32-bit floating point. Maximum quality, 2x FP16 size.",
            bitsPerParameter: 32,
            sizeReductionVsFP16: -100,
            qualityScore: 10,
            speedScore: 2,
            perplexityIncrease: 0,
            recommendedUseCases: ["Training", "Reference", "Never for inference on mobile"],
            notRecommendedFor: ["All inference use cases"],
            minRAMGB: 8.0,
            llamaCppSupport: "Always"
        ),
    ]

    public static func info(for format: QuantizationFormat) -> QuantizationInfo {
        all.first { $0.format == format } ?? all[3] // Default to Q4_K_M
    }
}

// MARK: - Quantization Recommendation

/// Recommendation for quantization selection.
public struct QuantizationRecommendation: Sendable, Codable, Hashable {
    public let format: QuantizationFormat
    public let reason: String
    public let confidence: Double // 0-1
    public let estimatedRAMGB: Double
    public let estimatedSpeedTokensPerSec: Double?
    public let estimatedQualityScore: Int
    public let tradeoffs: [String]

    public static func recommend(
        forModelSize parameterCount: Double, // in billions
        availableRAMGB: Double,
        useCase: QuantizationUseCase = .general,
        preferSpeed: Bool = false,
        preferQuality: Bool = false,
        isMobile: Bool = true
    ) -> [QuantizationRecommendation] {
        let modelSizeFP16GB = parameterCount * 2.0 // FP16 = 2 bytes per param
        let targetSizeGB = min(modelSizeFP16GB * 0.5, availableRAMGB * 0.7) // Max 70% RAM, prefer 50% of FP16

        var recommendations: [QuantizationRecommendation] = []

        for info in QuantizationInfo.all {
            // Skip FP32 for mobile
            if isMobile && info.format == .f32 { continue }

            // Check RAM fit
            let estimatedSizeGB = modelSizeFP16GB * (1.0 - info.sizeReductionVsFP16 / 100.0)
            let estimatedRAM = estimatedSizeGB * 1.2 // Add 20% for KV cache overhead

            if estimatedRAM > availableRAMGB * 0.85 { continue } // 85% safety margin

            var score = 0.0
            var reasons: [String] = []
            var tradeoffs: [String] = []

            // Base score from use case
            switch useCase {
            case .general:
                if info.format == .q4KM || info.format == .iq4XS {
                    score += 0.4
                    reasons.append("Best balance for general use")
                }
            case .speed:
                score += Double(info.speedScore) / 10.0 * 0.5
                reasons.append("Optimized for speed")
            case .quality:
                score += Double(info.qualityScore) / 10.0 * 0.5
                reasons.append("Optimized for quality")
            case .reasoning:
                if info.qualityScore >= 7 {
                    score += 0.3
                    reasons.append("Good for reasoning")
                }
            case .coding:
                if info.qualityScore >= 7 && info.format != .q2K && info.format != .q3KM {
                    score += 0.3
                    reasons.append("Suitable for coding")
                }
            case .lowRAM:
                if estimatedRAM < availableRAMGB * 0.5 {
                    score += 0.3
                    reasons.append("Fits comfortably in RAM")
                }
            case .battery:
                if info.speedScore >= 7 && info.qualityScore >= 6 {
                    score += 0.3
                    reasons.append("Good battery efficiency")
                }
            }

            // Preference adjustments
            if preferSpeed {
                score += Double(info.speedScore) / 10.0 * 0.2
                tradeoffs.append("Prioritizing speed over quality")
            }
            if preferQuality {
                score += Double(info.qualityScore) / 10.0 * 0.2
                tradeoffs.append("Prioritizing quality over speed")
            }

            // RAM efficiency bonus
            let ramRatio = estimatedRAM / availableRAMGB
            if ramRatio < 0.4 {
                score += 0.1
                reasons.append("Very comfortable RAM fit")
            } else if ramRatio < 0.6 {
                score += 0.05
                reasons.append("Good RAM fit")
            } else if ramRatio > 0.8 {
                score -= 0.1
                tradeoffs.append("Tight RAM fit - may cause memory pressure")
            }

            // Mobile-specific adjustments
            if isMobile {
                if info.format == .q8_0 || info.format == .f16 {
                    score -= 0.15
                    tradeoffs.append("Large size may cause thermal throttling on mobile")
                }
                if info.format == .q2K || info.format == .iq3XXS {
                    score -= 0.2
                    tradeoffs.append("Significant quality loss on mobile workloads")
                }
            }

            // Estimate speed (rough heuristic based on Q4_K_M baseline)
            let baselineTPS = estimateBaselineTPS(parameterCount: parameterCount)
            let estimatedTPS = baselineTPS * Double(info.speedScore) / 8.0

            let confidence = min(max(score, 0), 1)
            let reason = reasons.isEmpty ? "Compatible quantization" : reasons.joined(separator: "; ")

            recommendations.append(QuantizationRecommendation(
                format: info.format,
                reason: reason,
                confidence: confidence,
                estimatedRAMGB: estimatedRAM,
                estimatedSpeedTokensPerSec: estimatedTPS,
                estimatedQualityScore: info.qualityScore,
                tradeoffs: tradeoffs
            ))
        }

        return recommendations.sorted { $0.confidence > $1.confidence }
    }

    static func estimateBaselineTPS(parameterCount: Double) -> Double {
        // Rough estimates for iPhone 17 Pro with Q4_K_M
        switch parameterCount {
        case 0..<0.5: return 120
        case 0.5..<1.0: return 80
        case 1.0..<2.0: return 45
        case 2.0..<3.0: return 35
        case 3.0..<4.0: return 25
        case 4.0..<7.0: return 18
        default: return 12
        }
    }
}

/// Use case for quantization selection.
public enum QuantizationUseCase: String, CaseIterable, Sendable, Codable {
    case general      = "General Chat"
    case speed        = "Maximum Speed"
    case quality      = "Maximum Quality"
    case reasoning    = "Complex Reasoning"
    case coding       = "Coding Assistant"
    case lowRAM       = "Low RAM Device"
    case battery      = "Battery Efficiency"

    public var description: String {
        switch self {
        case .general:    return "Balanced quality and speed for everyday chat"
        case .speed:      return "Fastest inference, accept quality loss"
        case .quality:    return "Best quality, accept slower speed"
        case .reasoning:  return "Optimized for multi-step reasoning tasks"
        case .coding:     return "Good for code generation and analysis"
        case .lowRAM:     return "Fits in constrained memory"
        case .battery:    return "Optimized for battery life"
        }
    }
}

// MARK: - Quantization Comparison

/// Side-by-side quantization comparison for a specific model.
public struct QuantizationComparison: Sendable, Codable, Hashable {
    public let modelName: String
    public let parameterCount: Double
    public let availableRAMGB: Double
    public let comparisons: [QuantizationComparisonRow]

    public struct QuantizationComparisonRow: Sendable, Codable, Hashable {
        public let format: QuantizationFormat
        public let estimatedSizeGB: Double
        public let estimatedRAMGB: Double
        public let estimatedTPS: Double
        public let qualityScore: Int
        public let speedScore: Int
        public let perplexityIncrease: Double
        public let fitsInRAM: Bool
        public let recommendation: String

        public var sizeFormatted: String {
            String(format: "%.2f GB", estimatedSizeGB)
        }
        public var ramFormatted: String {
            String(format: "%.2f GB", estimatedRAMGB)
        }
        public var tpsFormatted: String {
            String(format: "%.1f tok/s", estimatedTPS)
        }
    }

    public static func compare(
        modelName: String,
        parameterCount: Double,
        availableRAMGB: Double
    ) -> QuantizationComparison {
        let modelSizeFP16GB = parameterCount * 2.0
        let baselineTPS = QuantizationRecommendation.estimateBaselineTPS(parameterCount: parameterCount)

        var rows: [QuantizationComparisonRow] = []

        for info in QuantizationInfo.all {
            let estimatedSizeGB = modelSizeFP16GB * (1.0 - info.sizeReductionVsFP16 / 100.0)
            let estimatedRAM = estimatedSizeGB * 1.2
            let estimatedTPS = baselineTPS * Double(info.speedScore) / 8.0
            let fits = estimatedRAM <= availableRAMGB * 0.85

            var recommendation = ""
            if info.format == .q4KM || info.format == .iq4XS {
                recommendation = "⭐ Recommended"
            } else if !fits {
                recommendation = "❌ Exceeds RAM"
            } else if info.format == .q2K || info.format == .iq3XXS {
                recommendation = "⚠️ Quality loss"
            } else if info.format == .q8_0 || info.format == .f16 {
                recommendation = "⚠️ Large size"
            } else {
                recommendation = "✓ Viable"
            }

            rows.append(QuantizationComparisonRow(
                format: info.format,
                estimatedSizeGB: estimatedSizeGB,
                estimatedRAMGB: estimatedRAM,
                estimatedTPS: estimatedTPS,
                qualityScore: info.qualityScore,
                speedScore: info.speedScore,
                perplexityIncrease: info.perplexityIncrease,
                fitsInRAM: fits,
                recommendation: recommendation
            ))
        }

        return QuantizationComparison(
            modelName: modelName,
            parameterCount: parameterCount,
            availableRAMGB: availableRAMGB,
            comparisons: rows
        )
    }

    public var recommendedRow: QuantizationComparisonRow? {
        comparisons.first { $0.format == .q4KM || $0.format == .iq4XS }
    }

    public var viableRows: [QuantizationComparisonRow] {
        comparisons.filter { $0.fitsInRAM && $0.format != .f32 }
    }
}

// MARK: - Auto-Selection

/// Automatic quantization selection based on device and model.
@MainActor
public final class QuantizationManager: ObservableObject, Sendable {
    public static let shared = QuantizationManager()

    @Published public private(set) var deviceRAMGB: Double = 8.0 // Default, updated from DeviceCapabilityRegistry

    private init() {
        updateDeviceRAM()
    }

    public func updateDeviceRAM(_ ramGB: Double? = nil) {
        if let ram = ramGB {
            deviceRAMGB = ram
        } else {
            // Try to get from DeviceCapabilityRegistry if available
            deviceRAMGB = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
        }
    }

    /// Auto-select best quantization for a model on current device.
    public func autoSelectQuantization(
        forModel model: CatalogModel,
        useCase: QuantizationUseCase = .general
    ) -> QuantizationVariant? {
        let recommendations = QuantizationRecommendation.recommend(
            forModelSize: model.parameterCount.billionValue,
            availableRAMGB: deviceRAMGB,
            useCase: useCase,
            isMobile: true
        )

        // Find first available variant matching recommendation
        for rec in recommendations {
            if let variant = model.variants.first(where: { $0.quantization == rec.format && $0.isAvailable }) {
                return variant
            }
        }

        // Fallback: first available that fits
        return model.variants
            .filter { $0.isAvailable }
            .first { variant in
                let info = QuantizationInfo.info(for: variant.quantization)
                let estimatedRAM = variant.approxRAMGB
                return estimatedRAM <= deviceRAMGB * 0.85
            }
    }

    /// Get all quantization variants for a model with fitness scores.
    public func getVariantsWithFitness(for model: CatalogModel) -> [(variant: QuantizationVariant, fitness: Double, fits: Bool)] {
        model.variants.compactMap { variant in
            guard variant.isAvailable else { return nil }
            let info = QuantizationInfo.info(for: variant.quantization)
            let fits = variant.approxRAMGB <= deviceRAMGB * 0.85

            var fitness = 0.0
            if variant.quantization == .q4KM || variant.quantization == .iq4XS {
                fitness += 0.5
            }
            if fits {
                fitness += 0.3
                let ramRatio = variant.approxRAMGB / deviceRAMGB
                if ramRatio < 0.4 { fitness += 0.2 }
                else if ramRatio < 0.6 { fitness += 0.1 }
            } else {
                fitness -= 0.5
            }
            fitness += Double(info.qualityScore) / 10.0 * 0.2
            fitness += Double(info.speedScore) / 10.0 * 0.1

            return (variant, min(max(fitness, 0), 1), fits)
        }
        .sorted { $0.fitness > $1.fitness }
    }

    /// Generate comparison view data for UI.
    public func generateComparison(for model: CatalogModel) -> QuantizationComparison {
        QuantizationComparison.compare(
            modelName: model.name,
            parameterCount: model.parameterCount.billionValue,
            availableRAMGB: deviceRAMGB
        )
    }
}

// MARK: - Helpers

extension String {
    /// Extract billion value from parameter count string (e.g., "2B" -> 2.0, "1.2B" -> 1.2)
    var billionValue: Double {
        let cleaned = self.replacingOccurrences(of: "B", with: "").replacingOccurrences(of: "b", with: "")
        return Double(cleaned) ?? 0
    }
}